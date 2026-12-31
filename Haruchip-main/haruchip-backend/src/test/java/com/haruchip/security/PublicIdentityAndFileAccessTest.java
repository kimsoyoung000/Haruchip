package com.haruchip.security;

import com.haruchip.support.ApiTestSupport;
import com.haruchip.file.FileUploadIntegrationTest;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class PublicIdentityAndFileAccessTest extends ApiTestSupport {
    @Test
    void uuidInResponsesAndJwtAndNumericIdsRejected() throws Exception {
        Account a = signup("번호검증");
        Account b = signup("다른회원");
        assertThat(a.id()).matches(com.haruchip.domain.user.service.PublicUserIds.PATTERN);
        var claims = om.readTree(new String(Base64.getUrlDecoder().decode(a.token().split("\\.")[1]), StandardCharsets.UTF_8));
        assertThat(claims.get("sub").asText()).isEqualTo(a.id());
        mvc.perform(json(get("/api/users/me"), a, null))
                .andExpect(jsonPath("$.id").value(a.id())).andExpect(jsonPath("$.uid").value(a.id()));
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", "1"))).andExpect(status().isBadRequest());
        mvc.perform(json(get("/api/users/search?q=다른회원"), a, null)).andExpect(jsonPath("$[0].id").value(b.id()));
        mvc.perform(json(put("/api/friends/" + b.id() + "/alias"), a, Map.of("alias", "위조")))
                .andExpect(status().isNotFound());
    }

    @Test
    void copiedPhotoRequiresLoginAndCurrentFriendship() throws Exception {
        Account a = signup("사진주인");
        Account b = signup("사진친구");
        Account stranger = signup("비친구");
        var uploaded = read(mvc.perform(multipart("/api/files")
                .file(new MockMultipartFile("file", "me.png", "image/png", FileUploadIntegrationTest.image("png")))
                .header("Authorization", a.bearer())).andExpect(status().isCreated()).andReturn());
        String url = uploaded.get("url").asText();
        String path = "/api/files/" + uploaded.get("fileName").asText();
        mvc.perform(json(patch("/api/users/me"), a, Map.of("profileImageUrl", url))).andExpect(status().isOk());
        mvc.perform(get(path)).andExpect(status().isUnauthorized());
        mvc.perform(json(get(path), a, null)).andExpect(status().isOk()).andExpect(header().string("Cache-Control", "no-store"));
        mvc.perform(json(get(path), stranger, null)).andExpect(status().isNotFound());
        mvc.perform(json(get("/api/users/search?q=사진주인"), b, null)).andExpect(jsonPath("$[0].profileImageUrl").doesNotExist());
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id()))).andExpect(status().isOk());
        mvc.perform(json(get(path), b, null)).andExpect(status().isNotFound());
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null)).andExpect(status().isOk());
        mvc.perform(json(get(path), b, null)).andExpect(status().isOk());
        mvc.perform(json(get("/api/users/search?q=사진주인"), b, null)).andExpect(jsonPath("$[0].profileImageUrl").value(url));
        mvc.perform(json(post("/api/friends/" + b.id() + "/block"), a, null)).andExpect(status().isOk());
        mvc.perform(json(get(path), b, null)).andExpect(status().isNotFound());
    }

    @Test
    void sharedPhotosRequireCurrentMembershipAndUploaderConsent() throws Exception {
        Account owner = signup("공유사진주인");
        Account member = signup("공유사진멤버");
        Account stranger = signup("공유외부인");
        String code = "MIL-PHOTO-TEST";
        for (Account who : new Account[]{owner, member}) {
            mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), who, Map.of("type", "MILITARY")))
                    .andExpect(status().isOk());
        }
        var upload = read(mvc.perform(multipart("/api/files")
                .file(new MockMultipartFile("file", "photo.png", "image/png", FileUploadIntegrationTest.image("png")))
                .header("Authorization", owner.bearer())).andExpect(status().isCreated()).andReturn());
        String url = upload.get("url").asText();
        String path = "/api/files/" + upload.get("fileName").asText();
        mvc.perform(json(get(path), member, null)).andExpect(status().isNotFound());
        // URL을 아는 다른 멤버가 주인의 개인 사진을 임의로 공개할 수 없다.
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), member,
                Map.of("payload", Map.of("photoUrl", url)))).andExpect(status().isNotFound());
        mvc.perform(json(put("/api/shared-rooms/" + code + "/payload"), owner,
                Map.of("payload", Map.of("photos", java.util.List.of(Map.of("url", url)))))).andExpect(status().isOk());
        mvc.perform(json(get(path), member, null)).andExpect(status().isOk());
        mvc.perform(json(get(path), stranger, null)).andExpect(status().isNotFound());
        // 프로필로 지정된 사진은 같은 방 멤버여도 친구가 아니면 거부한다.
        mvc.perform(json(patch("/api/users/me"), owner, Map.of("profileImageUrl", url))).andExpect(status().isOk());
        mvc.perform(json(get(path), member, null)).andExpect(status().isNotFound());
        mvc.perform(json(patch("/api/users/me"), owner, Map.of("profileImageUrl", ""))).andExpect(status().isOk());
        mvc.perform(json(delete("/api/shared-rooms/" + code + "/members/" + member.id()), owner, null))
                .andExpect(status().isNoContent());
        mvc.perform(json(get(path), member, null)).andExpect(status().isNotFound());
        mvc.perform(json(get(path), owner, null)).andExpect(status().isOk());
        // 강퇴된 사람은 같은 코드로 다시 들어올 수 없다
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), member, Map.of("type", "MILITARY")))
                .andExpect(status().isNotFound());
        mvc.perform(json(post("/api/shared-rooms/" + code + "/join"), stranger, Map.of("type", "MILITARY")))
                .andExpect(status().isOk());
        mvc.perform(json(delete("/api/shared-rooms/" + code + "/members/me"), owner, null))
                .andExpect(status().isNoContent());
        // 공유된 기록은 현재 방 멤버가 읽으며, 업로더에게도 자기 파일 접근권은 유지된다.
        mvc.perform(json(get(path), stranger, null)).andExpect(status().isOk());
        mvc.perform(json(get(path), member, null)).andExpect(status().isNotFound());
        mvc.perform(json(get(path), owner, null)).andExpect(status().isOk());
    }

    @Test
    void knowingAnotherUuidDoesNotGrantRoomAccess() throws Exception {
        Account host = signup("방주인");
        Account outsider = signup("외부인");
        var room = read(mvc.perform(json(post("/api/rooms"), host, Map.of("name", "검증방", "member", Map.of("name", "방주인"))))
                .andExpect(status().isCreated()).andReturn());
        String path = "/api/rooms/" + room.get("id").asText();
        mvc.perform(json(get(path), outsider, null)).andExpect(status().isNotFound());
        mvc.perform(json(delete(path + "/members/" + host.id()), outsider, null)).andExpect(status().isNotFound());
    }
}
