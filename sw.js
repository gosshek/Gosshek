/* 진우볼링 상주클럽 명단 — 홈 화면 앱 실행용 서비스 워커
   항상 네트워크를 먼저 시도하고, 실패했을 때만 마지막으로 받은 화면을 보여줍니다. */
var CACHE = "jinwoo-roster-v117";
var SHELL = ["./", "./index.html", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png"];

self.addEventListener("install", function (event) {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE).then(function (cache) {
      return cache.addAll(SHELL).catch(function () {});
    })
  );
});

self.addEventListener("activate", function (event) {
  event.waitUntil(
    caches.keys().then(function (keys) {
      return Promise.all(keys.map(function (key) {
        return key === CACHE ? null : caches.delete(key);
      }));
    }).then(function () { return self.clients.claim(); })
  );
});

self.addEventListener("fetch", function (event) {
  var request = event.request;
  if (request.method !== "GET") return;
  var url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  /* 화면(HTML)은 항상 새로 받아 옵니다. GitHub Pages가 10분 캐시를 주기 때문에 그대로 두면
     새로 배포한 내용이 늦게 보입니다. */
  var isNavigate = request.mode === "navigate";
  event.respondWith(
    fetch(request, isNavigate ? { cache: "reload" } : undefined).then(function (response) {
      if (response && response.status === 200 && response.type === "basic" && !url.search) {
        var copy = response.clone();
        caches.open(CACHE).then(function (cache) { cache.put(request, copy); }).catch(function () {});
      }
      return response;
    }).catch(function () {
      return caches.match(request, { ignoreSearch: true }).then(function (cached) {
        if (cached) return cached;
        return caches.match(new URL("index.html", self.registration.scope).href);
      });
    })
  );
});
