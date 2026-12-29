package com.haruchip.friend;

import com.haruchip.support.ApiTestSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.transaction.annotation.Transactional;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class FriendIntegrationTest extends ApiTestSupport {

    @Test
    @DisplayName("요청 → 상대에게 incoming → 수락하면 양쪽 accepted, 별명은 나에게만")
    void requestAcceptAlias() throws Exception {
        Account a = signup("에이");
        Account b = signup("비이");

        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id())))
                .andExpect(status().isOk()).andExpect(jsonPath("$.status").value("pending"));
        mvc.perform(json(get("/api/friends"), b, null))
                .andExpect(jsonPath("$[0].status").value("incoming"))
                .andExpect(jsonPath("$[0].targetUser.id").value(a.id()))
                .andExpect(jsonPath("$[0].targetUser.email").doesNotExist());

        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null))
                .andExpect(jsonPath("$.status").value("accepted"));
        mvc.perform(json(get("/api/friends"), a, null)).andExpect(jsonPath("$[0].status").value("accepted"));

        mvc.perform(json(put("/api/friends/" + b.id() + "/alias"), a, Map.of("alias", "단짝")))
                .andExpect(jsonPath("$.alias").value("단짝"));
        mvc.perform(json(get("/api/friends"), b, null)).andExpect(jsonPath("$[0].alias").doesNotExist());
    }

    @Test
    @DisplayName("다시 알림은 보낸 사람만, 10분에 한 번, 수락 뒤에는 불가")
    void remind() throws Exception {
        Account a = signup("알림에이");
        Account b = signup("알림비이");
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id()))).andExpect(status().isOk());
        mvc.perform(json(post("/api/friends/" + a.id() + "/remind"), b, null)).andExpect(status().isNotFound());
        mvc.perform(json(post("/api/friends/" + b.id() + "/remind"), a, null))
                .andExpect(status().isOk()).andExpect(jsonPath("$.remindedAt").exists());
        mvc.perform(json(get("/api/friends"), b, null)).andExpect(jsonPath("$[0].remindedAt").exists());
        mvc.perform(json(post("/api/friends/" + b.id() + "/remind"), a, null))
                .andExpect(status().isTooManyRequests()).andExpect(jsonPath("$.code").value("F004"));
        mvc.perform(json(post("/api/friends/" + a.id() + "/accept"), b, null)).andExpect(status().isOk());
        mvc.perform(json(post("/api/friends/" + b.id() + "/remind"), a, null)).andExpect(status().isNotFound());
    }

    @Test
    @DisplayName("서로 요청하면 자동 친구, 자기 자신 요청 400, 내가 보낸 요청은 내가 수락 못 함")
    void mutualAndGuards() throws Exception {
        Account a = signup("상호에이");
        Account b = signup("상호비이");
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", a.id())))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("F001"));
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", b.id()))).andExpect(status().isOk());
        mvc.perform(json(post("/api/friends/" + b.id() + "/accept"), a, null))
                .andExpect(status().isNotFound()).andExpect(jsonPath("$.code").value("F003"));
        mvc.perform(json(post("/api/friends/requests"), b, Map.of("targetUserId", a.id())))
                .andExpect(jsonPath("$.status").value("accepted"));
    }

    @Test
    @DisplayName("차단하면 관계가 사라지고 상대는 다시 요청할 수 없음, 해제 후 가능")
    void blockFlow() throws Exception {
        Account a = signup("차단자");
        Account b = signup("피차단");
        mvc.perform(json(post("/api/friends/requests"), b, Map.of("targetUserId", a.id())));
        mvc.perform(json(post("/api/friends/" + b.id() + "/block"), a, null)).andExpect(jsonPath("$.status").value("blocked"));
        mvc.perform(json(get("/api/friends"), b, null)).andExpect(jsonPath("$.length()").value(0));
        mvc.perform(json(post("/api/friends/requests"), b, Map.of("targetUserId", a.id())))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.code").value("F002"));
        mvc.perform(json(delete("/api/friends/" + b.id() + "/block"), a, null)).andExpect(status().isNoContent());
        mvc.perform(json(post("/api/friends/requests"), b, Map.of("targetUserId", a.id()))).andExpect(status().isOk());
    }

    @Test
    @DisplayName("잘못된 ID 형식은 500 이 아니라 400")
    void badIds() throws Exception {
        Account a = signup("형식");
        mvc.perform(json(post("/api/friends/abc/accept"), a, null)).andExpect(status().isBadRequest());
        mvc.perform(json(post("/api/friends/requests"), a, Map.of("targetUserId", "1 or 1=1"))).andExpect(status().isBadRequest());
    }
}
