package com.haruchip.push;

import com.haruchip.domain.push.PushMessage;
import com.haruchip.domain.push.repository.DeviceTokenRepository;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
@RecordApplicationEvents
class DeviceIntegrationTest extends ApiTestSupport {

    @Autowired
    DeviceTokenRepository tokens;

    @Autowired
    ApplicationEvents events;

    @Test
    @DisplayName("기기 토큰은 마지막에 로그인한 계정 것이 되고, 남의 토큰은 못 지운다")
    void registerAndUnregister() throws Exception {
        Account a = signup("기기에이");
        Account b = signup("기기비이");
        Map<String, String> body = Map.of("token", "fcm-token_1:abc");

        mvc.perform(json(put("/api/devices"), a, body)).andExpect(status().isNoContent());
        mvc.perform(json(put("/api/devices"), b, body)).andExpect(status().isNoContent());
        assertThat(tokens.findAll()).hasSize(1);

        mvc.perform(json(delete("/api/devices"), a, body)).andExpect(status().isNoContent());
        assertThat(tokens.findAll()).hasSize(1);
        mvc.perform(json(delete("/api/devices"), b, body)).andExpect(status().isNoContent());
        assertThat(tokens.findAll()).isEmpty();
    }

    @Test
    @DisplayName("친구 요청·다시 알림·수락 때마다 알림이 한 번씩 나간다")
    void friendEvents() throws Exception {
        Account a = signup("알림하나");
        Account b = signup("알림둘");
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())));
        mvc.perform(json(post("/api/friends/" + b.id() + "/remind"), a, null));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null));

        assertThat(events.stream(PushMessage.class).map(PushMessage::title))
                .containsExactly("친구 요청", "친구 요청", "친구 수락");
    }
}
