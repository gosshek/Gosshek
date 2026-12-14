/* 검증용 가짜 supabase-js — realtime 채널만 흉내 냅니다(실제 DB 연결 없음) */
(function () {
  function chain() {
    var o = {};
    ["on", "subscribe", "unsubscribe", "send", "track", "presenceState", "remove"].forEach(function (k) {
      o[k] = function () { return o; };
    });
    return o;
  }
  window.supabase = {
    createClient: function () {
      return {
        channel: function () { return chain(); },
        removeChannel: function () { return Promise.resolve("ok"); },
        from: function () { return { select: function () { return Promise.resolve({ data: [], error: null }); } }; },
        auth: {
          getSession: function () { return Promise.resolve({ data: { session: null } }); },
          signOut: function () { return Promise.resolve({ error: null }); }
        }
      };
    }
  };
})();
