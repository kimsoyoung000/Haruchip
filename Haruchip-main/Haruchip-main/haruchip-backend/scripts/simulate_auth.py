#!/usr/bin/env python3
"""
하루칩 백엔드 전체 API 시뮬레이션 (인증·데이터·친구·모임방·공유방·사진) (실행 중인 서버에 실제 HTTP 요청).

사용:  python3 -I scripts/simulate_auth.py [BASE_URL]
       (기본 http://localhost:8080, 만료 토큰 검사를 하려면 JWT_SECRET 환경변수 필요)

각 단계마다 [PASS]/[FAIL] 을 출력하고, 마지막에 요약과 생성된 테스트 계정 ID 를 남긴다.
"""
import base64
import hashlib
import hmac
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080"
UA = "HaruchipSimulator/1.0 (macOS)"
results = []
created_user_ids = []


def call(method, path, body=None, token=None, headers=None):
    data = json.dumps(body, ensure_ascii=False).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method)
    req.add_header("User-Agent", UA)
    if data is not None:
        req.add_header("Content-Type", "application/json; charset=utf-8")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            raw = r.read().decode()
            return r.status, (json.loads(raw) if raw else None), dict(r.headers)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            parsed = json.loads(raw) if raw else None
        except json.JSONDecodeError:
            parsed = raw
        return e.code, parsed, dict(e.headers)


def upload(path, filename, data, token, folder=None):
    boundary = "----haruchip" + uuid.uuid4().hex
    parts = []
    if folder is not None:
        parts.append(f"--{boundary}\r\nContent-Disposition: form-data; name=\"folder\"\r\n\r\n{folder}\r\n".encode())
    parts.append((f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{filename}\"\r\n"
                  f"Content-Type: application/octet-stream\r\n\r\n").encode() + data + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    req = urllib.request.Request(BASE + path, data=b"".join(parts), method="POST")
    req.add_header("Content-Type", f"multipart/form-data; boundary={boundary}")
    req.add_header("User-Agent", UA)
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=15) as r:
            return r.status, json.loads(r.read().decode() or "null")
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, json.loads(raw) if raw else None
        except json.JSONDecodeError:
            return e.code, raw


def check(name, cond, detail=""):
    results.append((name, bool(cond)))
    mark = "PASS" if cond else "FAIL"
    print(f"[{mark}] {name}" + ("  — 응답 상세는 비밀값 보호를 위해 생략" if not cond else ""))
    return cond


def expect(name, status, body, want_status, want_code=None):
    ok = status == want_status and (want_code is None or (isinstance(body, dict) and body.get("code") == want_code))
    return check(name, ok, f"got {status} {body}")


def signup(email, pw="haruchip123", nick="소영", marketing=False):
    return call("POST", "/api/auth/signup", {
        "email": email, "password": pw, "nickname": nick,
        "serviceTermsAgreed": True, "privacyPolicyAgreed": True, "marketingAgreed": marketing})


def make_expired_token(user_id):
    secret = os.environ.get("JWT_SECRET")
    if not secret:
        return None
    b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
    header = b64(json.dumps({"alg": "HS256"}).encode())
    now = int(time.time())
    payload = b64(json.dumps({"iss": "haruchip", "sub": str(user_id), "role": "USER", "typ": "access",
                              "iat": now - 7200, "exp": now - 3600}).encode())
    sig = hmac.new(base64.b64decode(secret), f"{header}.{payload}".encode(), hashlib.sha256).digest()
    return f"{header}.{payload}.{b64(sig)}"


def main():
    run = uuid.uuid4().hex[:6]
    email_a = f"sim_a_{run}@haruchip.com"
    email_b = f"sim_b_{run}@haruchip.com"
    print(f"== 하루칩 시뮬레이션 시작 ({BASE}, run={run}) ==\n")

    print("-- 1. 서버 상태 / 이메일 중복확인")
    s, b, _ = call("GET", "/api/health")
    check("health = UP", s == 200 and b == {"status": "UP"}, f"{s} {b}")
    s, b, _ = call("GET", f"/api/auth/check-email?email={email_a}")
    check("가입 전 이메일 사용 가능", s == 200 and b.get("available") is True, f"{s} {b}")

    print("\n-- 2. 이메일 회원가입")
    s, a, _ = signup(email_a, nick="소영", marketing=True)
    if not check("회원가입 201", s == 201, f"{s} {a}"):
        return
    user_a = a["user"]
    created_user_ids.append(user_a["id"])
    check("응답 user 가 Flutter AppUser 키 규격과 일치",
          set(["id", "uid", "email", "provider", "nickname", "tag", "fullHandle", "avatarIcon",
               "isDeleted", "createdAt"]).issubset(user_a.keys()), str(user_a.keys()))
    check("id 는 무작위 UUID v4 문자열", isinstance(user_a["id"], str) and str(uuid.UUID(user_a["id"], version=4)) == user_a["id"])
    claims = json.loads(base64.urlsafe_b64decode(a["accessToken"].split(".")[1] + "=="))
    check("JWT에도 내부 순번 대신 공개 UUID만 포함", claims["sub"] == user_a["id"])
    check("provider=local, 한글 닉네임 보존", user_a["provider"] == "local" and user_a["nickname"] == "소영")
    check("배틀태그 4자리 + fullHandle", len(user_a["tag"]) == 4 and user_a["fullHandle"] == f"소영#{user_a['tag']}")
    check("시각은 UTC 'Z' 형식", user_a["createdAt"].endswith("Z") and user_a["marketingAgreedAt"].endswith("Z"))
    check("isNewUser=true, 토큰 발급", a["isNewUser"] and a["accessToken"] and a["refreshToken"] and a["expiresIn"] == 1800)
    s, b, _ = call("GET", f"/api/auth/check-email?email={email_a}")
    check("가입 후 이메일 사용 불가", b.get("available") is False)

    s, b, _ = signup(email_a.upper(), nick="중복")
    expect("같은 이메일(대문자) 재가입 409 A001", s, b, 409, "A001")
    s, b, _ = call("POST", "/api/auth/signup", {"email": "not-email", "password": "short", "nickname": "a b",
                                                 "serviceTermsAgreed": False, "privacyPolicyAgreed": False})
    expect("입력값 오류 400 C001", s, b, 400, "C001")
    check("필드별 에러 사유 제공", isinstance(b, dict) and len(b.get("errors", [])) >= 4, str(b))

    print("\n-- 3. 이메일 로그인")
    s, b, _ = call("POST", "/api/auth/login", {"email": email_a, "password": "wrongpass1"})
    expect("비밀번호 틀림 401 A002", s, b, 401, "A002")
    s, b, _ = call("POST", "/api/auth/login", {"email": f"nobody_{run}@haruchip.com", "password": "haruchip123"})
    expect("없는 계정도 같은 401 A002 (계정 존재 노출 안 함)", s, b, 401, "A002")
    s, login_a, _ = call("POST", "/api/auth/login", {"email": f"  {email_a.upper()} ", "password": "haruchip123"})
    check("로그인 200 (이메일 공백/대소문자 정규화)", s == 200 and login_a["isNewUser"] is False, f"{s} {login_a}")
    access = login_a["accessToken"]

    print("\n-- 4. 토큰으로 내 정보 (세션 복원)")
    s, b, _ = call("GET", "/api/users/me")
    expect("토큰 없음 401 C002", s, b, 401, "C002")
    s, b, _ = call("GET", "/api/users/me", token=access[:-2] + "xx")
    expect("위조 토큰 401 A003", s, b, 401, "A003")
    expired = make_expired_token(user_a["id"])
    if expired:
        s, b, _ = call("GET", "/api/users/me", token=expired)
        expect("만료 토큰 401 A004 (→ 클라이언트가 /refresh)", s, b, 401, "A004")
    s, b, _ = call("GET", "/api/users/me", token=access)
    check("내 정보 200", s == 200 and b["id"] == user_a["id"] and b["email"] == email_a, f"{s} {b}")

    print("\n-- 5. 프로필 / 약관")
    s, b, _ = call("PATCH", "/api/users/me", {"nickname": "하루소영", "avatarIcon": "simple_cat"}, token=access)
    check("닉네임·아바타 수정", s == 200 and b["nickname"] == "하루소영" and b["avatarIcon"] == "simple_cat", f"{s} {b}")
    s, b, _ = call("PATCH", "/api/users/me", {"nickname": "공백 있음"}, token=access)
    expect("공백 닉네임 거부 400", s, b, 400)
    s, b, _ = call("PUT", "/api/users/me/consent",
                   {"serviceTermsAgreed": True, "privacyPolicyAgreed": True, "marketingAgreed": False}, token=access)
    check("약관 저장 + 마케팅 철회 시 marketingAgreedAt 제거",
          s == 200 and "marketingAgreedAt" not in b and b["requiredTermsAgreed"] is True, f"{s} {b}")
    s, b, _ = call("PUT", "/api/users/me/consent",
                   {"serviceTermsAgreed": False, "privacyPolicyAgreed": True, "marketingAgreed": False}, token=access)
    expect("필수약관 미동의 400 U003", s, b, 400, "U003")

    print("\n-- 6. 앱 데이터 동기화 (Firestore appData 대체)")
    categories = json.dumps([{"id": "cat_1", "categoryKey": "couple", "name": "우리 사랑 💕",
                              "metadata": {"startDate": "2025-03-01", "reunions": []}}], ensure_ascii=False)
    s, _, _ = call("PUT", "/api/users/me/app-data/haruchip.categories.v1", {"json": categories}, token=access)
    check("카테고리 저장 204", s == 204, str(s))
    s, _, _ = call("PUT", "/api/users/me/app-data/haruchip.plans.v1", {"json": "[]"}, token=access)
    s, b, _ = call("GET", "/api/users/me/app-data", token=access)
    check("저장한 데이터 그대로 조회 (한글·이모지 보존)",
          s == 200 and b.get("haruchip.categories.v1") == categories and b.get("haruchip.plans.v1") == "[]", f"{s} {b}")
    s, b, _ = call("PUT", "/api/users/me/app-data/haruchip.big.v1", {"json": "x" * (900 * 1024 + 1)}, token=access)
    expect("900KiB 초과 413 C005", s, b, 413, "C005")
    s, b, _ = call("PUT", "/api/users/me/app-data/bad%20key", {"json": "[]"}, token=access)
    expect("잘못된 키 400", s, b, 400)

    print("\n-- 7. 두 번째 사용자: 데이터 격리 + 친구 검색")
    s, bb, _ = signup(email_b, nick="친구비")
    created_user_ids.append(bb["user"]["id"])
    access_b = bb["accessToken"]
    s, b, _ = call("GET", "/api/users/me/app-data", token=access_b)
    check("B 는 A 의 데이터를 볼 수 없음", s == 200 and b == {}, f"{s} {b}")
    handle_a = f"하루소영#{user_a['tag']}"
    s, b, _ = call("GET", "/api/users/search?q=" + urllib.request.quote(handle_a), token=access_b)
    check("닉네임#태그 정확 검색", s == 200 and len(b) == 1 and b[0]["fullHandle"] == handle_a, f"{s} {b}")
    check("검색 결과에 이메일 노출 안 됨", s == 200 and b and "email" not in b[0])
    s, b, _ = call("GET", "/api/users/search?q=" + urllib.request.quote("하루"), token=access_b)
    check("닉네임 접두사 검색", s == 200 and any(u["id"] == user_a["id"] for u in b), f"{s} {b}")
    s, b, _ = call("GET", "/api/users/search?q=" + urllib.request.quote("하"), token=access_b)
    check("1글자 검색은 빈 결과 (보안 M-2)", s == 200 and b == [], f"{s} {b}")
    s, b, _ = call("PATCH", "/api/users/me", {"profileImageUrl": "https://attacker.example/t.png"}, token=access_b)
    expect("외부 URL 프로필 사진 거부 400 U006 (보안 M-3)", s, b, 400, "U006")
    s, b, _ = call("PATCH", "/api/users/me", {"nickname": "하루칩운영자"}, token=access_b)
    expect("금칙어 닉네임 거부 400 U007 (보안 L-2)", s, b, 400, "U007")

    print("\n-- 8. 토큰 갱신 (rotation + 탈취 감지)")
    r1 = login_a["refreshToken"]
    s, b, _ = call("POST", "/api/auth/refresh", {"refreshToken": r1})
    check("refresh 200 + 새 refresh 발급", s == 200 and b["refreshToken"] != r1, f"{s} {b}")
    r2 = b["refreshToken"]
    s, b, _ = call("GET", "/api/users/me", token=b["accessToken"])
    check("새 access 토큰 사용 가능", s == 200)
    s, b, _ = call("POST", "/api/auth/refresh", {"refreshToken": r1})
    expect("이미 쓴 refresh 재사용 401 A005", s, b, 401, "A005")
    s, b, _ = call("POST", "/api/auth/refresh", {"refreshToken": r2})
    expect("재사용 감지 후 같은 사용자 토큰 전부 폐기", s, b, 401, "A005")

    print("\n-- 9. 로그아웃")
    s, lg, _ = call("POST", "/api/auth/login", {"email": email_a, "password": "haruchip123"})
    s, _, _ = call("POST", "/api/auth/logout", {"refreshToken": lg["refreshToken"]})
    check("로그아웃 204", s == 204, str(s))
    s, _, _ = call("POST", "/api/auth/logout", {"refreshToken": lg["refreshToken"]})
    check("로그아웃 반복 호출도 204 (멱등)", s == 204, str(s))
    s, b, _ = call("POST", "/api/auth/refresh", {"refreshToken": lg["refreshToken"]})
    expect("로그아웃한 refresh 로 갱신 불가", s, b, 401, "A005")

    print("\n-- 10. 소셜 로그인 (키 미설정 상태 동작)")
    s, b, _ = call("POST", "/api/auth/social/google", {"idToken": "fake"})
    expect("구글: 클라이언트ID 미설정 503 A008", s, b, 503, "A008")
    s, b, _ = call("POST", "/api/auth/social/kakao", {"accessToken": "fake-token"})
    expect("카카오: 앱 ID 미설정이면 다른 앱 토큰을 못 거르므로 503 A008 (보안 H-3)", s, b, 503, "A008")
    s, b, _ = call("POST", "/api/auth/social/apple", {"idToken": "fake"})
    expect("애플: 제거됨 → 미지원 400 A007", s, b, 400, "A007")
    s, b, _ = call("POST", "/api/auth/social/naver", {"accessToken": "fake-token"})
    expect("네이버: Client ID 미설정이면 503 A008 (보안 M-6)", s, b, 503, "A008")
    s, b, _ = call("POST", "/api/auth/social/kakao", {})
    expect("카카오: 토큰 누락 400", s, b, 400, "C001")
    s, b, _ = call("POST", "/api/auth/social/facebook", {"accessToken": "x"})
    expect("미지원 provider 400 A007", s, b, 400, "A007")

    print("\n-- 11. 로그인 기록")
    s, lg2, _ = call("POST", "/api/auth/login", {"email": email_a, "password": "haruchip123"})
    access = lg2["accessToken"]
    s, hist, _ = call("GET", "/api/users/me/login-history", token=access)
    types = [(h["eventType"], h["success"]) for h in hist] if s == 200 else []
    check("로그인 기록 조회 200", s == 200, f"{s} {hist}")
    check("가입·실패·성공·갱신·로그아웃 모두 기록",
          ("SIGNUP", True) in types and ("LOGIN", False) in types and ("LOGIN", True) in types
          and ("REFRESH", True) in types and ("LOGOUT", True) in types, str(types))
    check("IP / User-Agent 기록", s == 200 and hist[0].get("ipAddress") and hist[0].get("userAgent") == UA, str(hist[:1]))
    failed = [h for h in hist if not h["success"]]
    check("실패 기록에 실패 코드 저장", failed and failed[0].get("failureCode") in ("A002", "A005"), str(failed[:1]))

    print("\n-- 12. CORS (Flutter Web 개발 서버)")
    s, _, h = call("OPTIONS", "/api/auth/login", headers={
        "Origin": "http://localhost:5173", "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "content-type"})
    check("localhost Origin 허용", s == 200 and h.get("Access-Control-Allow-Origin") == "http://localhost:5173", f"{s} {h}")
    s, _, h = call("OPTIONS", "/api/auth/login", headers={
        "Origin": "https://evil.example.com", "Access-Control-Request-Method": "POST"})
    check("외부 Origin 차단", s == 403, f"{s}")

    print("\n-- 13. 친구 (Firestore friend_requests 대체)")
    s, c3, _ = signup(f"sim_c_{run}@haruchip.com", nick="친구씨")
    created_user_ids.append(c3["user"]["id"])
    access_c = c3["accessToken"]
    uid_a, uid_b, uid_c = user_a["id"], bb["user"]["id"], c3["user"]["id"]
    s, b, _ = call("POST", "/api/friends/requests", {"targetUserId": uid_c}, token=access)
    check("친구 요청 → pending", s == 200 and b.get("status") == "pending", f"{s} {b}")
    s, b, _ = call("GET", "/api/friends", token=access_c)
    check("상대에게 incoming 으로 보임 (이메일 미노출)", s == 200 and b and b[0]["status"] == "incoming"
          and "email" not in b[0]["targetUser"], f"{s} {b}")
    s, b, _ = call("POST", f"/api/friends/{uid_a}/accept", token=access_c)
    check("수락 → accepted", s == 200 and b.get("status") == "accepted", f"{s} {b}")
    s, b, _ = call("PUT", f"/api/friends/{uid_c}/alias", {"alias": "단짝"}, token=access)
    check("별명은 나에게만", s == 200 and b.get("alias") == "단짝")
    s, b, _ = call("POST", f"/api/friends/abc/accept", token=access)
    expect("잘못된 ID 형식은 500 이 아니라 400", s, b, 400)

    print("\n-- 14. 모임방 (Firestore scheduleRooms/inviteCodes 대체)")
    s, room, _ = call("POST", "/api/rooms", {"name": "연말 모임 🎄", "categoryTag": "친구",
                                             "member": {"name": "소영", "icon": "🐻", "colorHex": "#FFE699"}}, token=access)
    check("방 생성 201 + HC- 초대코드", s == 201 and room["inviteCode"].startswith("HC-"), f"{s} {room}")
    rid, code = room["id"], room["inviteCode"]
    s, b, _ = call("POST", "/api/rooms/join", {"code": code.lower(), "member": {"name": "친구씨", "icon": "🐰"}}, token=access_c)
    check("초대코드(소문자)로 참가 joined", s == 200 and b["result"] == "joined", f"{s} {b}")
    s, b, _ = call("POST", "/api/rooms/join", {"code": "HC-NOPE99", "member": {"name": "x"}}, token=access_c)
    check("없는 코드 notFound", b.get("result") == "notFound", str(b))
    call("PUT", f"/api/rooms/{rid}/availability/me", {"dates": {"2026-12-24": [{"start": "19:00", "end": "22:00"}]}}, token=access_c)
    s, _, _ = call("PUT", f"/api/rooms/{rid}/confirmed-date", {"date": "2026-12-24"}, token=access)
    check("방장 날짜 확정 204", s == 204, str(s))
    s, b, _ = call("PUT", f"/api/rooms/{rid}/confirmed-date", {"date": "2026-12-25"}, token=access_c)
    expect("일반 멤버 확정 시도 403 R002", s, b, 403, "R002")
    s, b, _ = call("POST", f"/api/rooms/{rid}/comments", {"id": f"c-{run}", "content": "좋아요!"}, token=access_c)
    check("댓글 작성자명은 서버 멤버 정보 (사칭 불가)", s == 200 and b["authorName"] == "친구씨", f"{s} {b}")
    s, b, _ = call("POST", f"/api/rooms/{rid}/events", {"id": f"e-{run}", "title": "케이크", "date": "2026-12-24T00:00:00.000",
                                                         "isAllDay": True, "participantUids": [uid_a, "99999999"]}, token=access_c)
    check("공유 일정 등록 (비멤버 참여자 제거)", s == 200 and b["participantUids"] == [uid_a], f"{s} {b}")
    s, b, _ = call("GET", "/api/rooms", token=access)
    r0 = b[0] if s == 200 and b else {}
    check("방장 화면에 멤버2·가능일·확정·댓글·일정 반영",
          len(r0.get("members", [])) == 2 and r0.get("dates", {}).get("2026-12-24") == [uid_c]
          and r0.get("confirmedDate") == "2026-12-24" and r0.get("meetingComments", [{}])[0].get("content") == "좋아요!"
          and r0.get("events", [{}])[0].get("title") == "케이크", f"{s} {b}")
    s, b, _ = call("GET", f"/api/rooms/{rid}", token=access_b)
    expect("비멤버 방 조회 404 R001 (존재 여부 숨김)", s, b, 404, "R001")

    print("\n-- 15. 공유방 (커플 파트너 / 군대)")
    ids = sorted([uid_a, uid_c])
    pair = f"couple_{ids[0]}_{ids[1]}"
    s, b, _ = call("POST", f"/api/shared-rooms/{pair}/join", {"type": "CATEGORY_PARTNER", "partnerUserId": uid_c}, token=access)
    check("친구끼리 커플 공유방 생성", s == 200 and b.get("created") is True, f"{s} {b}")
    call("PUT", f"/api/shared-rooms/{pair}/payload", {"payload": {"sharedMetadata": {"startDate": "2025-03-01"}}}, token=access)
    s, b, _ = call("GET", f"/api/shared-rooms/{pair}", token=access_c)
    check("상대가 공유 데이터 조회", s == 200 and b["payload"]["sharedMetadata"]["startDate"] == "2025-03-01", f"{s} {b}")
    s, b, _ = call("GET", f"/api/shared-rooms/{pair}", token=access_b)
    expect("제3자 공유방 조회 404", s, b, 404, "S001")
    s, _, _ = call("DELETE", f"/api/rooms/{rid}/members/{uid_c}", token=access)
    check("방장이 멤버 내보내기 204 (보안 M-8)", s == 204, str(s))
    s, b, _ = call("GET", f"/api/rooms/{rid}", token=access_c)
    expect("내보낸 멤버는 방 조회 404", s, b, 404, "R001")
    s, b, _ = call("POST", f"/api/shared-rooms/{pair}/join", {"type": "CATEGORY_PARTNER", "partnerUserId": uid_a}, token=access_b)
    expect("제3자 공유방 참가 불가", s, b, 404)
    mil = f"MIL-{run[:4].upper()}-TEST"
    call("POST", f"/api/shared-rooms/{mil}/join", {"type": "MILITARY"}, token=access)
    call("PUT", f"/api/shared-rooms/{mil}/payload", {"payload": {"dischargeDate": "2027-06-01"}}, token=access)
    s, b, _ = call("POST", f"/api/shared-rooms/{mil}/join", {"type": "MILITARY"}, token=access_c)
    check("군대 공유 코드로 참가 → 기존 데이터 받음", s == 200 and b["payload"].get("dischargeDate") == "2027-06-01", f"{s} {b}")
    call("POST", f"/api/friends/{uid_c}/block", token=access)
    s, b, _ = call("GET", f"/api/shared-rooms/{pair}", token=access_c)
    expect("차단당한 전 파트너는 커플 공유방 접근 불가 404 (보안 H-1)", s, b, 404, "S001")
    s, b, _ = call("GET", f"/api/shared-rooms/{pair}", token=access)
    check("차단한 본인은 공유방 계속 사용", s == 200, f"{s} {b}")

    print("\n-- 16. 사진 업로드 (Firebase Storage 대체)")
    import zlib, struct
    def _chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = (b"\x89PNG\r\n\x1a\n" + _chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
           + _chunk(b"tEXt", b"GPS\x00lat=37.5665") + _chunk(b"IDAT", zlib.compress(b"\x00\xff\xe6\x99"))
           + _chunk(b"IEND", b""))
    s, b = upload("/api/files", "../../evil.png", png, access, folder="../../etc")
    check("PNG 업로드 201 + 무작위 파일명", s == 201 and len(b.get("fileName", "")) == 40 and ".." not in b["url"], f"{s} {b}")
    if s == 201:
        photo_url = b["url"]
        photo_path = "/api/files/" + b["fileName"]
        s0, _, _ = call("GET", photo_path)
        check("복사한 사진 주소도 비로그인 접근 401", s0 == 401)
        s0, _, _ = call("GET", photo_path, token=access_b)
        check("개인 사진은 다른 로그인 사용자도 404", s0 == 404)
        s0, _, _ = call("PUT", f"/api/shared-rooms/{mil}/payload",
                         {"payload": {"photoUrl": photo_url}}, token=access_c)
        check("남의 사진을 공유방에 임의 등록 불가", s0 == 404)
        s0, _, _ = call("PUT", f"/api/shared-rooms/{mil}/payload",
                         {"payload": {"photoUrl": photo_url}}, token=access)
        check("업로더가 공유방에 자기 사진 등록", s0 == 200)
        req_shared = urllib.request.Request(photo_url, headers={"Authorization": "Bearer " + access_c})
        with urllib.request.urlopen(req_shared) as r:
            check("현재 공유방 멤버는 공유 사진 조회 가능", r.status == 200 and r.headers.get("Cache-Control") == "no-store")
        call("DELETE", f"/api/shared-rooms/{mil}/members/{uid_c}", token=access)
        s0, _, _ = call("GET", photo_path, token=access_c)
        check("내보낸 공유방 멤버의 사진 접근 즉시 거부", s0 == 404)
        req = urllib.request.Request(photo_url, headers={"Authorization": "Bearer " + access})
        with urllib.request.urlopen(req) as r:
            served = r.read()
            check("업로드 이미지 인증 조회 + nosniff", r.status == 200 and r.headers.get("Content-Type") == "image/png"
                  and r.headers.get("X-Content-Type-Options") == "nosniff")
            check("저장된 사진에서 위치정보 텍스트 제거됨 (보안 M-5)", b"GPS" not in served and served.startswith(b"\x89PNG"))
    s, b = upload("/api/files", "photo.jpg", b"<script>alert(1)</script>", access)
    expect("이미지가 아닌 파일(.jpg 위장) 거부 400", s, b, 400, "FL01")
    s, b = upload("/api/files", "a.png", png, None)
    expect("비로그인 업로드 401", s, b, 401)

    print("\n-- 17. 회원 탈퇴")
    s, _, _ = call("DELETE", "/api/users/me", token=access_b)
    check("B 탈퇴 204", s == 204, str(s))
    s, b, _ = call("GET", "/api/users/me", token=access_b)
    expect("탈퇴 후 기존 access 토큰으로 접근 403 A009", s, b, 403, "A009")
    s, b, _ = call("POST", "/api/auth/login", {"email": email_b, "password": "haruchip123"})
    expect("탈퇴 계정 로그인 불가 401", s, b, 401, "A002")
    s, b, _ = call("POST", "/api/auth/refresh", {"refreshToken": bb["refreshToken"]})
    expect("탈퇴 계정 refresh 불가", s, b, 401, "A005")
    s, b, _ = call("GET", "/api/rooms", token=access_b)
    expect("탈퇴 후 남은 access 토큰으로 방 목록도 불가 403 (보안 M-1)", s, b, 403, "A009")
    s, b2, _ = signup(email_b, nick="재가입")
    check("같은 이메일로 재가입 가능 (새 계정)", s == 201 and b2["user"]["id"] != bb["user"]["id"], f"{s} {b2}")
    if s == 201:
        created_user_ids.append(b2["user"]["id"])

    print("\n-- 18. 로그인 잠금 (보안 H-2)")
    s, lk, _ = signup(f"sim_lock_{run}@haruchip.com", nick="잠금테스트")
    created_user_ids.append(lk["user"]["id"])
    codes = [call("POST", "/api/auth/login", {"email": f"sim_lock_{run}@haruchip.com", "password": f"wrongpw{i}x"})[0] for i in range(5)]
    check("틀린 비밀번호 5회는 401", codes == [401] * 5, str(codes))
    s, b, _ = call("POST", "/api/auth/login", {"email": f"sim_lock_{run}@haruchip.com", "password": "haruchip123"})
    expect("6번째는 맞는 비밀번호여도 15분 잠금 429 A011", s, b, 429, "A011")

    passed = sum(1 for _, ok in results if ok)
    print(f"\n== 결과: {passed}/{len(results)} 통과 ==")
    for name, ok in results:
        if not ok:
            print("  실패:", name)
    print("생성된 테스트 계정 ID:", ", ".join(created_user_ids), f"(이메일 sim_*_{run}@haruchip.com)")
    sys.exit(0 if passed == len(results) else 1)


if __name__ == "__main__":
    main()
