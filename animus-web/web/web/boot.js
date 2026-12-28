// Colors the page before the program is there, by the rule of
// theme_choice.dart, and says so when the program does not come.
(() => {
  let picked = null;
  try { picked = localStorage.getItem('animus.theme'); } catch (_) {}
  const light = picked === 'light' || picked !== 'dark' && matchMedia('(prefers-color-scheme: light)').matches;
  document.documentElement.classList.add(light ? 'light' : 'dark');
  document.querySelector('meta[name=theme-color]').content = light ? '#ffffff' : '#1b1c1f';

  // main.client.dart removes #loading once it runs.
  const failed = () => {
    const splash = document.getElementById('loading');
    if (!splash || splash.querySelector('button')) return;
    splash.querySelector('p').textContent = 'The editor did not load.';
    const reload = document.createElement('button');
    reload.type = 'button';
    reload.textContent = 'Reload';
    reload.addEventListener('click', () => location.reload());
    splash.append(reload);
  };
  addEventListener('error', event => {
    if (/main\.client\.dart\.js/.test(event.target?.src || '')) failed();
  }, true);
  setTimeout(failed, 20000);
})();
