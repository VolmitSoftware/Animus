// Reads a file of the site: its bytes, null when the site does not have it,
// or an error when it did not arrive. A page on disk may not fetch. Script
// tags load its files instead: site.py writes each one a second time as a
// script under files/.
(() => {
  const fromDisk = path => new Promise(resolve => {
    const script = document.createElement('script');
    let text = null;
    script.receive = value => { text = value; };
    script.onload = () => { script.remove(); resolve(text); };
    script.onerror = () => { script.remove(); resolve(null); };
    script.src = 'files/' + path + '.js';
    document.head.append(script);
  });
  window.appFile = async path => {
    if (location.protocol === 'file:') {
      const text = await fromDisk(path);
      return text === null ? null : Uint8Array.from(atob(text), part => part.charCodeAt(0));
    }
    const answer = await fetch(path);
    // The host answers an unknown address with the page itself.
    const page = (answer.headers.get('content-type') || '').startsWith('text/html');
    if (answer.status === 404 || page && !path.endsWith('.html')) return null;
    if (!answer.ok) throw new Error(path + ': HTTP ' + answer.status);
    return new Uint8Array(await answer.arrayBuffer());
  };
})();
