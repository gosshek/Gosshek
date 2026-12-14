import re
src = open('index.html', encoding='utf-8').read()

harness = r'''
  /* ===== HARNESS (검증용 · 배포본에는 없음) ===== */
  var HARNESS = (function () { try { return /[?&]harness=1/.test(location.search); } catch (e) { return false; } })();
  /* 콘솔 에러 수집 (검증용) */
  window.__errs = [];
  try {
    window.addEventListener("error", function (e) { window.__errs.push("error: " + String(e.message || e)); });
    window.addEventListener("unhandledrejection", function (e) { window.__errs.push("rejection: " + String(e.reason)); });
    var __ce = console.error;
    console.error = function () {
      try { window.__errs.push("console.error: " + Array.prototype.map.call(arguments, function (x) { return String(x); }).join(" ")); } catch (e) {}
      return __ce.apply(console, arguments);
    };
  } catch (e) {}
  function hDemo() {
    /* 점수·명단·조편성 전부 이 페이지 안에서만 만듭니다 (DB는 읽지도 쓰지도 않음) */
    try { localStorage.removeItem(DSP_LOCAL_KEY); } catch (e) {}
    CONFIG = normalizeConfig({
      scoreboard: { scope: "12_3" },
      display: { order: ["trio12", "trio3", "scotch", "mixed"],
        on: { trio12: true, trio3: true, scotch: true, mixed: false }, auto: true, sec: 6, layout: "auto", saved: false }
    });
    var t = 0;
    var NAMES = ["김민수", "이정희", "박선영", "최동현", "정미라", "강현우", "조은비", "윤재호",
      "장소연", "임태식", "한지운", "서미경", "오세훈", "신유나", "권도현", "황보라",
      "문준호", "백지현", "남기훈", "심아름"];
    function scoreFor(tm, size) {
      var players = [], base0 = 108 + ((t * 13) % 72);
      for (var i = 0; i < size; i++) {
        var nm = (tm.rosterNames || [])[i] || NAMES[(t * 3 + i) % NAMES.length];
        var base = base0 + i * 7;
        players.push({ name: nm, handicap: (i === 1 || i === 2) ? 15 : 0,
          g1: base + (i % 4), g2: base + 5 - (i % 3) });
      }
      t++;
      SCORES[tm.key] = { team_key: tm.key, group_no: tm.group || 1, team_name: tm.name,
        players: players, updated_at: new Date().toISOString() };
    }
    sbTeamList("trio").forEach(function (tm, i) {
      if (i % 8 === 7) return;          /* 일부 팀은 입력 전으로 둡니다 */
      scoreFor(tm, 3);
    });
    sbTeamList("scotch").forEach(function (tm, i) {
      if (i % 9 === 8) return;
      scoreFor(tm, 2);
    });
    /* 혼성: 조편성 12팀 + 팀별 대표 1명 점수만 */
    mgBuildPlayers();
    MG.teams = mgEmptyTeams();
    MG.leaderKeys = {};
    var pool = MG.players.slice();
    pool.forEach(function (p, i) { MG.teams[i % MG.teams.length].push(p); });
    MG.teams.forEach(function (tp) {
      if (!tp.length) return;
      var lead = null;
      for (var i = 0; i < tp.length; i++) if (tp[i].avg === 200) { lead = tp[i]; break; }
      if (!lead) lead = tp[0];
      MG.leaderKeys[lead.key] = true;
    });
    MG.loaded = true;
    MG.loading = false;
    MG.teams.forEach(function (tp, idx) {
      if (!tp.length) return;
      var lead = mgLeaderOf(tp) || tp[0];
      var group = idx < MG.group1 ? 1 : 2;
      var no = group === 1 ? idx + 1 : idx - MG.group1 + 1;
      var key = "mixedteam:" + group + ":" + no;
      var base = 126 + ((idx * 11) % 48);
      SCORES[key] = { team_key: key, group_no: group, team_name: lead.name,
        players: [{ name: lead.name, handicap: 15, g1: base + 3, g2: base }],
        updated_at: new Date().toISOString() };
    });
    SCORES_LOADED = true;
    /* 하네스: 실제 DB를 읽지도 쓰지도 않도록 막아 둡니다 */
    loadScores = function () { return Promise.resolve(SCORES); };
    loadOverrides = function () { return Promise.resolve([]); };
    saveSiteConfig = function () { return Promise.resolve(); };
  }
'''

a = "  /* ---------- 시작 ---------- */\n  bindTeamAddSheet();"
assert src.count(a) == 1
src = src.replace(a, harness + "\n  /* ---------- 시작 ---------- */\n  bindTeamAddSheet();")

b = """  session = readStoredSession();
  renderAuthUI();

  loadOverrides(true).then(function () {
    return loadWebData().catch(function () {}).then(function () {
      if (dbHasData()) markDbState();
      else markWebState();
    });
  });"""
assert src.count(b) == 1
nb = """  session = readStoredSession();
  if (HARNESS) {
    var hPayload = btoa(JSON.stringify({ sub: "00000000-0000-0000-0000-000000000001", role: "authenticated" })).replace(/=+$/, "");
    session = { access_token: "x." + hPayload + ".y", refresh_token: "harness",
      expires_at: Date.now() + 86400000 * 30, user: { id: "00000000-0000-0000-0000-000000000001" } };
    profile = { id: "00000000-0000-0000-0000-000000000001", display_name: "형용 님", club_name: "", role: "admin", perms: {} };
  }
  renderAuthUI();

  if (HARNESS) {
    hDemo();
    renderStats();
    render();
  } else loadOverrides(true).then(function () {
    return loadWebData().catch(function () {}).then(function () {
      if (dbHasData()) markDbState();
      else markWebState();
    });
  });"""
src = src.replace(b, nb)

d = """  startRealtime();
  startPolling();
  loadScores(true);"""
assert src.count(d) == 1
src = src.replace(d, """  if (!HARNESS) {
    startRealtime();
    startPolling();
    loadScores(true);
  }""")

e = """  loadExtraApps().catch(function () {});
  /* 최신 공지 1줄을 상단 스트립에 미리 보여 줍니다 */
  loadNotices().catch(function () {});"""
if src.count(e) == 1:
    src = src.replace(e, """  if (!HARNESS) {
    loadExtraApps().catch(function () {});
    /* 최신 공지 1줄을 상단 스트립에 미리 보여 줍니다 */
    loadNotices().catch(function () {});
  }""")

f = """  if (session) {
    ensureFresh().then(function (s) {
      if (!s) { renderAuthUI(); return null; }
      return loadProfile().then(function () {
        renderAuthUI();
        render();
      });
    }).catch(function () {});
  }"""
assert src.count(f) == 1
src = src.replace(f, """  if (session && !HARNESS) {
    ensureFresh().then(function (s) {
      if (!s) { renderAuthUI(); return null; }
      return loadProfile().then(function () {
        renderAuthUI();
        render();
      });
    }).catch(function () {});
  }""")

src = src.replace('<title>상주연합대회</title>', '<title>검증용 하네스</title>')
open('mcheck.html', 'w', encoding='utf-8').write(src)

frame = '''<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8" />
<title>검증용 프레임</title>
<style>
  html,body{margin:0;height:100%;background:#7d848d;overflow:hidden;font-family:sans-serif}
  #w{position:absolute;left:0;top:0;transform-origin:top left}
  iframe{border:0;display:block;background:#f2f4f6}
</style>
</head>
<body>
<div id="w"><iframe id="f"></iframe></div>
<script>
  var q = new URLSearchParams(location.search);
  var W = Number(q.get("w") || 1920);
  var H = Number(q.get("h") || 1080);
  var sc = Number(q.get("sc") || 0);
  var u = q.get("u") || "mcheck.html?harness=1&display=1";
  var f = document.getElementById("f");
  f.width = W;
  f.height = H;
  f.src = u;
  var s = sc || Math.min(window.innerWidth / W, window.innerHeight / H);
  document.getElementById("w").style.transform = "scale(" + s + ")";
</script>
</body>
</html>
'''
open('mframe.html', 'w', encoding='utf-8').write(frame)
print("ok")
