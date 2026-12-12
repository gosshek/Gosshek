  /* 클럽 계정: 이메일 없이 클럽명+비밀번호로 로그인 (내부적으로는 클럽별 고정 이메일 사용) */
  var CLUB_SLUGS = {
    "온누리": "onnuri", "유니크": "unique", "예스": "yes", "핀플로우": "pinflow",
    "나포리": "napori", "브루클린": "brooklyn", "조이": "joy", "허리케인": "hurricane",
    "임팩트": "impact", "피닉스": "phoenix", "볼매": "bolmae"
  };

  function clubAccountEmail(club) {
    var slug = CLUB_SLUGS[club];
    if (!slug) {
      var h = 0;
      var t = String(club || "");
      for (var i = 0; i < t.length; i++) h = (h * 31 + t.charCodeAt(i)) % 99991;
      slug = "club" + h;
    }
    return "club-" + slug + "@jinwoo.local";
  }

  function fillClubOptions() {
    var dl = document.getElementById("clubOptions");
    if (dl) {
      dl.innerHTML = "";
      TRIO.forEach(function (c) {
        if (!c.club) return;
        var o = document.createElement("option");
        o.value = c.club;
        dl.appendChild(o);
      });
    }
    var sel = document.getElementById("authClubSel");
    if (!sel) return;
    var keep = sel.value;
    sel.innerHTML = "";
    TRIO.forEach(function (c) {
      if (!c.club) return;
      var o = document.createElement("option");
      o.value = c.club;
      o.textContent = c.club;
      sel.appendChild(o);
    });
    if (keep) {
      for (var i = 0; i < sel.options.length; i++) {
        if (sel.options[i].value === keep) sel.value = keep;
      }
    }
  }

  function syncAuthUI() {
    var admin = authPanel === "admin";
    var signup = authMode === "signup";
    document.getElementById("authTabClub").classList.toggle("active", !admin);
    document.getElementById("authTabAdmin").classList.toggle("active", admin);
    document.getElementById("authTabClub").setAttribute("aria-selected", admin ? "false" : "true");
    document.getElementById("authTabAdmin").setAttribute("aria-selected", admin ? "true" : "false");
    document.getElementById("authClubPanel").hidden = admin;
    document.getElementById("authAdminPanel").hidden = !admin;
    document.getElementById("authModeSignin").classList.toggle("active", !signup);
    document.getElementById("authModeSignup").classList.toggle("active", signup);
    document.getElementById("authNameRow").hidden = !signup;
    document.getElementById("authClubSubmit").textContent = signup ? "이 클럽으로 가입" : "로그인";
    document.getElementById("authTitle").textContent = admin ? "관리자 로그인" : (signup ? "클럽 계정 만들기" : "클럽 로그인");
    document.getElementById("authSubTitle").textContent = admin
      ? "이메일과 비밀번호로 로그인합니다."
      : "클럽명과 비밀번호만 입력하면 됩니다.";
    document.getElementById("authPassword").setAttribute("autocomplete", signup ? "new-password" : "current-password");
    document.getElementById("authClubNote").innerHTML = signup
      ? "가입하면 <b>회원</b>으로 시작해요. 관리자가 <b>👥 권한</b>에서 <b>클럽장</b>으로 승인하면 그 클럽 명단을 바로 고칠 수 있습니다."
      : "이 클럽 계정이 아직 없으면 <b>처음 가입</b>을 눌러 만드세요.";
    document.getElementById("authHint").innerHTML = admin
      ? "관리자 이메일 계정으로 로그인합니다."
      : "클럽 비밀번호는 클럽장끼리 공유하세요. 잊으면 관리자에게 알려 주세요.";
    var err2 = document.getElementById("authError2");
    err2.textContent = "";
    err2.classList.remove("show");
  }

  function openAuth(panel) {
    authPanel = panel === "admin" ? "admin" : "club";
    authMode = "signin";
    fillClubOptions();
    syncAuthUI();
    var errEl = document.getElementById("authError");
    errEl.textContent = "";
    errEl.classList.remove("show");
    openModal(document.getElementById("authModal"));
    setTimeout(function () {
      var target = authPanel === "admin" ? document.getElementById("authEmail") : document.getElementById("authClubSel");
      if (target && target.focus) target.focus();
    }, 80);
  }

  function authFail(msg, admin) {
    var errEl = document.getElementById(admin ? "authError2" : "authError");
    if (!errEl) return;
    errEl.textContent = msg;
    errEl.classList.add("show");
  }

  function setAuthBusy(on, admin, signup) {
    var b = document.getElementById(admin ? "authAdminSubmit" : "authClubSubmit");
    if (!b) return;
    b.disabled = on;
    b.textContent = on ? "처리 중…" : (admin ? "이메일로 로그인" : (signup ? "이 클럽으로 가입" : "로그인"));
  }

  function afterAuthOK() {
    var pw1 = document.getElementById("authPassword");
    var pw2 = document.getElementById("authPassword2");
    if (pw1) pw1.value = "";
    if (pw2) pw2.value = "";
    closeModal(document.getElementById("authModal"));
    renderAuthUI();
    render();
    loadOverrides(true);
    var msg = (profile.display_name || "회원") + " 님 환영해요 · " + roleLabel(profile.role);
    if (profile.role === "member") msg += " · 관리자 승인 후 명단 수정이 열립니다";
    toast(msg, 4200);
  }

  function submitClubAuth() {
    var clubSel = document.getElementById("authClubSel");
    var club = clubSel ? clubSel.value : "";
    var pw = document.getElementById("authPassword").value || "";
    var nameInput = document.getElementById("authName");
    var name = (nameInput.value || "").trim();
    var signup = authMode === "signup";
    if (!club) { authFail("클럽을 선택해 주세요."); return; }
    if (pw.length < 6) { authFail("비밀번호는 6자 이상으로 넣어 주세요."); return; }
    if (signup && !name) { authFail("이름을 넣어 주세요."); nameInput.focus(); return; }
    var email = clubAccountEmail(club);
    setAuthBusy(true, false, signup);
    var job = signup ? signUp(email, pw, name, club) : signIn(email, pw);
    job.then(function () {
      setAuthBusy(false, false, signup);
      if (!profile) { authFail("가입이 접수됐어요. 이메일 확인 후 로그인해 주세요."); return; }
      afterAuthOK();
    }).catch(function (err) {
      setAuthBusy(false, false, signup);
      var msg = err && err.message ? err.message : "로그인하지 못했어요.";
      if (signup && /가입된 이메일/.test(msg)) {
        msg = club + " 클럽 계정이 이미 있어요. 비밀번호로 로그인하거나, 비밀번호를 잊으셨으면 관리자에게 알려 주세요.";
      }
      authFail(msg);
    });
  }

  function submitAdminAuth() {
    var emailInput = document.getElementById("authEmail");
    var pwInput = document.getElementById("authPassword2");
    var email = (emailInput.value || "").trim();
    var pw = pwInput.value || "";
    if (!email || email.indexOf("@") < 1) { authFail("이메일을 정확히 넣어 주세요.", true); emailInput.focus(); return; }
    if (pw.length < 6) { authFail("비밀번호는 6자 이상으로 넣어 주세요.", true); pwInput.focus(); return; }
    setAuthBusy(true, true, false);
    signIn(email, pw).then(function () {
      setAuthBusy(false, true, false);
      if (!profile) { authFail("로그인하지 못했어요.", true); return; }
      afterAuthOK();
    }).catch(function (err) {
      setAuthBusy(false, true, false);
      authFail(err && err.message ? err.message : "로그인하지 못했어요.", true);
    });
  }

