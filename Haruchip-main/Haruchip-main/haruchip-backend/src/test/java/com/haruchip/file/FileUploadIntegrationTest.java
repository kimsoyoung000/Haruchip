package com.haruchip.file;

import com.fasterxml.jackson.databind.JsonNode;
import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.transaction.annotation.Transactional;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.zip.CRC32;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
public class FileUploadIntegrationTest extends ApiTestSupport {

    public static byte[] image(String format) throws Exception {
        BufferedImage img = new BufferedImage(4, 4, BufferedImage.TYPE_INT_RGB);
        img.setRGB(1, 1, 0xFFE699);
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        ImageIO.write(img, format, out);
        return out.toByteArray();
    }

    /** IHDR 바로 뒤에 위치정보처럼 생긴 tEXt 청크를 끼운 PNG */
    static byte[] pngWithText() throws Exception {
        byte[] png = image("png");
        byte[] data = "GPS\0lat=37.5665,lng=126.9780".getBytes(StandardCharsets.ISO_8859_1);
        ByteBuffer chunk = ByteBuffer.allocate(12 + data.length);
        chunk.putInt(data.length).put("tEXt".getBytes(StandardCharsets.US_ASCII)).put(data);
        CRC32 crc = new CRC32();
        crc.update("tEXt".getBytes(StandardCharsets.US_ASCII));
        crc.update(data);
        chunk.putInt((int) crc.getValue());
        int ihdrEnd = 8 + 12 + 13;
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.write(png, 0, ihdrEnd);
        out.write(chunk.array());
        out.write(png, ihdrEnd, png.length - ihdrEnd);
        return out.toByteArray();
    }

    /** SOI 뒤에 GPS 문자열이 든 APP1(EXIF) 세그먼트를 끼운 JPEG */
    static byte[] jpegWithExif() throws Exception {
        byte[] jpg = image("jpg");
        byte[] payload = "Exif\0\0GPSLatitude=37.5665;GPSLongitude=126.9780".getBytes(StandardCharsets.ISO_8859_1);
        int len = payload.length + 2;
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        out.write(jpg, 0, 2);
        out.write(new byte[]{(byte) 0xFF, (byte) 0xE1, (byte) (len >> 8), (byte) len});
        out.write(payload);
        out.write(jpg, 2, jpg.length - 2);
        return out.toByteArray();
    }

    private JsonNode upload(Account a, String filename, byte[] bytes) throws Exception {
        return read(mvc.perform(multipart("/api/files")
                        .file(new MockMultipartFile("file", filename, "application/octet-stream", bytes))
                        .header("Authorization", a.bearer()))
                .andExpect(status().isCreated()).andReturn());
    }

    @Test
    @DisplayName("PNG 업로드 → 무작위 파일명 URL → 인증 조회 (nosniff), 경로 조작 파일명/폴더 무시")
    void uploadAndServe() throws Exception {
        Account a = signup("업로더");
        JsonNode res = read(mvc.perform(multipart("/api/files")
                        .file(new MockMultipartFile("file", "../../evil.php", "text/html", image("png")))
                        .param("folder", "../../etc").header("Authorization", a.bearer()))
                .andExpect(status().isCreated()).andReturn());
        String name = res.get("fileName").asText();
        assertThat(name).matches("^[0-9a-f-]{36}\\.png$");
        assertThat(res.get("url").asText()).endsWith("/api/files/" + name);

        mvc.perform(get("/api/files/" + name).header("Authorization", a.bearer()))
                .andExpect(status().isOk())
                .andExpect(content().contentType("image/png"))
                .andExpect(header().string("X-Content-Type-Options", "nosniff"));
    }

    @Test
    @DisplayName("JPEG 의 EXIF(GPS) 와 PNG 의 텍스트 메타데이터는 저장 전에 제거되고 이미지는 그대로 열린다 (보안 리뷰 M-5)")
    void stripsLocationMetadata() throws Exception {
        Account a = signup("위치정보");
        for (var c : new Object[][]{{"photo.jpg", jpegWithExif()}, {"photo.png", pngWithText()}}) {
            byte[] original = (byte[]) c[1];
            assertThat(new String(original, StandardCharsets.ISO_8859_1)).contains("GPS");
            String name = upload(a, (String) c[0], original).get("fileName").asText();
            byte[] served = mvc.perform(get("/api/files/" + name).header("Authorization", a.bearer())).andReturn().getResponse().getContentAsByteArray();
            assertThat(new String(served, StandardCharsets.ISO_8859_1)).doesNotContain("GPS").doesNotContain("Exif");
            assertThat(ImageIO.read(new java.io.ByteArrayInputStream(served))).isNotNull();
        }
    }

    @Test
    @DisplayName("이미지가 아닌 파일(.jpg 위장)·깨진 PNG·HEIC 거부, 비로그인 업로드 401, 경로 조작 조회 404")
    void rejects() throws Exception {
        Account a = signup("거부");
        mvc.perform(multipart("/api/files")
                        .file(new MockMultipartFile("file", "photo.jpg", "image/jpeg", "<script>alert(1)</script>".getBytes()))
                        .header("Authorization", a.bearer()))
                .andExpect(status().isBadRequest());
        byte[] brokenPng = {(byte) 0x89, 'P', 'N', 'G', 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x7F, 'I', 'H', 'D', 'R'};
        mvc.perform(multipart("/api/files").file(new MockMultipartFile("file", "a.png", "image/png", brokenPng))
                .header("Authorization", a.bearer())).andExpect(status().isBadRequest());
        byte[] heic = {0, 0, 0, 0x18, 'f', 't', 'y', 'p', 'h', 'e', 'i', 'c', 0, 0, 0, 0};
        mvc.perform(multipart("/api/files").file(new MockMultipartFile("file", "a.heic", "image/heic", heic))
                .header("Authorization", a.bearer())).andExpect(status().isBadRequest());
        mvc.perform(multipart("/api/files").file(new MockMultipartFile("file", "a.png", "image/png", image("png"))))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/files/application.yml").header("Authorization", a.bearer())).andExpect(status().isNotFound());
        mvc.perform(get("/api/files/..%2F..%2Fbuild.gradle")).andExpect(status().is4xxClientError());
    }

    @Test
    @DisplayName("프로필 사진: 외부 URL·남의 파일 거부, 내 파일은 하루칩 주소로 정규화 (보안 리뷰 M-3)")
    void profileImageMustBeOwnUpload() throws Exception {
        Account a = signup("프로필주인");
        Account b = signup("남의파일");
        String mine = upload(a, "me.png", image("png")).get("fileName").asText();
        String others = upload(b, "b.png", image("png")).get("fileName").asText();

        mvc.perform(json(patch("/api/users/me"), a, Map.of("profileImageUrl", "https://attacker.example/track.png")))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("U006"));
        mvc.perform(json(patch("/api/users/me"), a, Map.of("profileImageUrl", "http://localhost/api/files/" + others)))
                .andExpect(status().isBadRequest());
        // 공격자 도메인에 내 파일 경로를 붙여도 하루칩 주소로 바뀌어 저장된다
        mvc.perform(json(patch("/api/users/me"), a, Map.of("profileImageUrl", "https://attacker.example/api/files/" + mine)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.profileImageUrl").value("http://localhost/api/files/" + mine));
        mvc.perform(json(patch("/api/users/me"), a, Map.of("profileImageUrl", "")))
                .andExpect(status().isOk()).andExpect(jsonPath("$.profileImageUrl").doesNotExist());
    }
}
