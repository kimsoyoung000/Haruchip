package com.haruchip.domain.push.service;

import com.google.auth.oauth2.GoogleCredentials;
import com.haruchip.domain.push.PushMessage;
import com.haruchip.domain.push.entity.DeviceToken;
import com.haruchip.domain.push.repository.DeviceTokenRepository;
import jakarta.annotation.PreDestroy;
import lombok.extern.slf4j.Slf4j;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionalEventListener;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;

import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

/**
 * FCM(HTTP v1) 발송. 서비스 계정 키 파일이 설정되지 않으면 아무것도 보내지 않는다.
 * 발송은 뒤에서 하므로 실패해도 친구 요청 같은 본 작업에는 영향이 없다.
 */
@Slf4j
@Component
public class PushSender {

    private final DeviceTokenRepository repository;
    /** 워커 수 / 대기열 상한 — 가득 차면 새 알림은 버린다(알림은 보조 기능이라 서버 메모리를 우선 보호) */
    static final int WORKERS = 4;
    static final int QUEUE_CAPACITY = 1000;

    private final ExecutorService executor = new ThreadPoolExecutor(
            WORKERS, WORKERS, 0L, TimeUnit.MILLISECONDS,
            new LinkedBlockingQueue<>(QUEUE_CAPACITY),
            r -> {
                Thread t = new Thread(r, "push-sender");
                t.setDaemon(true);
                return t;
            },
            (r, ex) -> log.warn("Push queue full — message dropped"));
    private final RestClient client;
    private final GoogleCredentials credentials;
    private final String url;

    public PushSender(DeviceTokenRepository repository,
                      @Value("${haruchip.push.credentials-file:}") String credentialsFile) throws IOException {
        this.repository = repository;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(Duration.ofSeconds(5));
        factory.setReadTimeout(Duration.ofSeconds(10));
        this.client = RestClient.builder().requestFactory(factory).build();
        if (credentialsFile.isBlank()) {
            this.credentials = null;
            this.url = null;
            log.info("Push disabled: haruchip.push.credentials-file is not set");
            return;
        }
        try (InputStream in = new FileInputStream(credentialsFile)) {
            var account = com.google.auth.oauth2.ServiceAccountCredentials.fromStream(in);
            this.credentials = account.createScoped("https://www.googleapis.com/auth/firebase.messaging");
            this.url = "https://fcm.googleapis.com/v1/projects/" + account.getProjectId() + "/messages:send";
        }
        log.info("Push enabled");
    }

    @TransactionalEventListener(fallbackExecution = true)
    public void onMessage(PushMessage message) {
        if (credentials == null) return;
        executor.execute(() -> send(message));
    }

    private void send(PushMessage message) {
        try {
            List<DeviceToken> devices = repository.findAllByUserId(message.userId());
            if (devices.isEmpty()) return;
            credentials.refreshIfExpired();
            String bearer = "Bearer " + credentials.getAccessToken().getTokenValue();
            for (DeviceToken device : devices) sendOne(bearer, device.getToken(), message);
        } catch (Exception e) {
            log.warn("Push failed: {}", e.getMessage());
        }
    }

    private void sendOne(String bearer, String token, PushMessage message) {
        try {
            client.post().uri(url)
                    .header("Authorization", bearer)
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(Map.of("message", Map.of(
                            "token", token,
                            "notification", Map.of("title", message.title(), "body", message.body()),
                            "android", Map.of("priority", "HIGH"))))
                    .retrieve().toBodilessEntity();
            log.info("Push sent: userId={}", message.userId());
        } catch (HttpClientErrorException.NotFound e) {
            repository.deleteByToken(token); // 앱을 지웠거나 만료된 토큰
        } catch (Exception e) {
            log.warn("Push to one device failed: {}", e.getMessage());
        }
    }

    @PreDestroy
    void shutdown() {
        executor.shutdown();
    }
}
