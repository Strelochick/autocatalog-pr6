// Retire only the legacy Flutter worker belonging to this application's scope.
// Previously installed workers keep controlling open pages after unregister(),
// so one navigation is required before loading the current Dart bundle.
(async function startAutoCatalog() {
  const base = new URL('.', document.baseURI);
  // Canonical hash routes always request the existing Pages root (HTTP 200).
  // Retain compatibility with previously shared path-based links.
  if (location.href) {
    const current = new URL(location.href);
    if (!current.hash && current.pathname.startsWith(base.pathname) &&
        current.pathname !== base.pathname &&
        !current.pathname.endsWith('/index.html') &&
        !current.pathname.endsWith('/404.html')) {
      const route = '/' + current.pathname.slice(base.pathname.length) + current.search;
      location.replace(base.href + '#' + route);
      return;
    }
  }
  const workerPath = new URL('flutter_service_worker.js', base).pathname;
  const flag = 'autocatalog-retired-worker:' + base.pathname;
  const message = text => {
    const element = document.getElementById('startup-message');
    if (element) element.textContent = text;
  };
  const isLegacy = worker => worker &&
    new URL(worker.scriptURL).origin === base.origin &&
    new URL(worker.scriptURL).pathname === workerPath;
  try {
    if ('serviceWorker' in navigator) {
      const registrations = await navigator.serviceWorker.getRegistrations();
      for (const registration of registrations) {
        const worker = registration.active || registration.waiting || registration.installing;
        if (registration.scope === base.href && isLegacy(worker)) {
          await registration.unregister();
        }
      }
      if (isLegacy(navigator.serviceWorker.controller)) {
        if (sessionStorage.getItem(flag) !== '1') {
          sessionStorage.setItem(flag, '1');
          message('Обновляем сохранённую версию приложения…');
          location.reload();
        } else {
          message('Закройте вкладку и откройте сайт снова, чтобы завершить обновление.');
        }
        return;
      }
      sessionStorage.removeItem(flag);
    }
  } catch (_) {
    message('Не удалось обновить приложение. Закройте вкладку и откройте сайт снова.');
    return;
  }
  const script = document.createElement('script');
  script.src = new URL('flutter_bootstrap.js', base).href;
  script.async = true;
  script.onerror = () => message('Не удалось загрузить приложение. Проверьте соединение и обновите страницу.');
  document.body.appendChild(script);
})();
