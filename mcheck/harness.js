/* 검증 하네스 (테스트 전용) — 실제 DB에 아무것도 쓰지 않습니다.
   ?t=admin | officer | captain | member | anon  로 계정 상태를 정합니다.
   site_config(대회 설정)는 2026-12-14 13:31 KST 실제 값(config-data.js)을 그대로 씁니다. */
(function () {
  var p = new URLSearchParams(location.search);
  var scen = p.get("t") || "anon";
  var PEOPLE = {
    admin: { id: "u-admin", display_name: "이형용", club_name: "임팩트", role: "admin", perms: {} },
    officer: { id: "u-off", display_name: "오재석", club_name: "", role: "officer", perms: { scoreboard: true } },
    "officer-noperm": { id: "u-off2", display_name: "상주이사", club_name: "", role: "officer", perms: {} },
    captain: { id: "u-cap", display_name: "나포리", club_name: "나포리", role: "captain", perms: {} },
    member: { id: "u-mem", display_name: "정회원", club_name: "온누리", role: "member", perms: {} },
    anon: null
  };
  var me = PEOPLE[scen] || null;
  window.__SCEN = scen;
  window.__errs = [];
  window.addEventListener("error", function (e) { window.__errs.push("error: " + String((e && e.message) || e)); });
  window.addEventListener("unhandledrejection", function (e) {
    window.__errs.push("rejection: " + String((e && e.reason && e.reason.message) || (e && e.reason)));
  });
  var realErr = console.error;
  console.error = function () {
    try { window.__errs.push(Array.prototype.map.call(arguments, String).join(" ")); } catch (x) {}
    return realErr.apply(console, arguments);
  };

  function b64url(s) { return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, ""); }
  if (me) {
    var tok = b64url('{"alg":"none","typ":"JWT"}') + "." + b64url(JSON.stringify({ sub: me.id, exp: Math.floor(Date.now() / 1000) + 3600 })) + ".sig";
    localStorage.setItem("jinwoo-supa-session", JSON.stringify({
      access_token: tok, refresh_token: "", expires_at: Date.now() + 3600000,
      user: { id: me.id, email: "test@test.local" }, user_id: me.id
    }));
  } else {
    localStorage.removeItem("jinwoo-supa-session");
  }

  window.__writes = [];
  var realFetch = window.fetch ? window.fetch.bind(window) : null;
  function J(obj, status) {
    return Promise.resolve(new Response(JSON.stringify(obj), {
      status: status || 200, headers: { "content-type": "application/json" }
    }));
  }
  function cfgRows() {
    return [{ id: "site_config", data: { config: window.__CFG }, updated_at: "2026-12-14T04:31:00Z", author_name: "이형용" }];
  }
  window.fetch = function (input, init) {
    var url = String(input && input.url ? input.url : input);
    init = init || {};
    var method = String(init.method || "GET").toUpperCase();
    if (url.indexOf("xcfeppwchecuoemxngkv.supabase.co") !== -1) {
      if (method !== "GET") { window.__writes.push(method + " " + url.replace(/^https?:\/\/[^/]+/, "")); return J([], 201); }
      if (url.indexOf("/auth/") !== -1) return J({});
      if (url.indexOf("/rest/v1/profiles") !== -1) return J(me ? [me] : []);
      if (url.indexOf("/rest/v1/roster_data") !== -1) {
        if (/id=eq\.site_config/.test(url)) return J(cfgRows());
        if (url.indexOf("select=id,data,updated_at,author_name") !== -1) return J(cfgRows());
        return J([]);
      }
      return J([]);
    }
    return realFetch ? realFetch(input, init) : J([]);
  };
})();
