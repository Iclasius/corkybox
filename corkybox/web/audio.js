'use strict';
// Aperçu et contrôle de compatibilité : un seul son à la fois.
window.CorkyPreview = (() => {
  let current = null;
  let timer = null;

  // Volume propre à chaque joueur, gardé par le navigateur du jeu.
  const stored = localStorage.getItem('corkybox:volume');
  let volume = stored === null ? 0.8 : Math.min(1, Math.max(0, Number(stored) || 0));

  const bar = (id) => document.getElementById(id);
  const two = (value) => String(Math.floor(value)).padStart(2, '0');
  const clock = (value) => `${two(value / 60)}:${two(value % 60)}`;

  function stop() {
    clearTimeout(timer);
    bar('previewBar').hidden = true;
    if (!current) return;
    current.pause();
    current.removeAttribute('src');
    current = null;
  }

  // Joue au plus `seconds` secondes à partir de la fraction `from` du morceau (0 = le début).
  // `done(ok, duréeEnSecondes)` indique si CEF sait lire la source.
  function play(address, seconds, done, from = 0, title = 'Aperçu') {
    stop();
    window.dispatchEvent(new Event('corkybox:preview')); // un seul son à la fois
    const audio = new Audio();
    current = audio;
    audio.volume = volume;
    audio.addEventListener('loadedmetadata', () => {
      if (current !== audio) return;
      const duration = Number.isFinite(audio.duration) ? Math.max(1, Math.round(audio.duration)) : null;
      // Un morceau court recule son départ pour garder `seconds` secondes à écouter.
      if (from && Number.isFinite(audio.duration)) {
        audio.currentTime = Math.max(0, Math.min(audio.duration * from, audio.duration - seconds));
      }
      done(true, duration);
      const start = audio.currentTime;
      const length = Math.max(1, Math.min(seconds, (audio.duration || seconds) - start));
      const show = () => {
        if (current !== audio) return;
        const at = Math.min(length, Math.max(0, audio.currentTime - start));
        bar('previewProgress').value = at / length;
        bar('previewTime').textContent = `${clock(at)} / ${clock(length)}`;
      };
      bar('previewTitle').textContent = `▶ ${title}`;
      bar('previewBar').hidden = false;
      show();
      audio.addEventListener('timeupdate', show);
      timer = setTimeout(stop, seconds * 1000);
    });
    audio.addEventListener('error', () => {
      if (current !== audio) return;
      current = null;
      done(false, null);
    });
    audio.addEventListener('ended', stop);
    audio.src = address;
    audio.play().catch(() => {});
  }

  // Cible aussi le son en cours, pour entendre le réglage tout de suite.
  const slider = document.getElementById('volume');
  const label = document.getElementById('volumeValue');
  const show = () => { label.textContent = `${Math.round(volume * 100)} %`; };
  slider.value = Math.round(volume * 100);
  show();
  slider.addEventListener('input', () => {
    volume = slider.value / 100;
    if (current) current.volume = volume;
    localStorage.setItem('corkybox:volume', String(volume));
    show();
  });

  bar('previewStop').addEventListener('click', stop);

  return { play, stop };
})();
