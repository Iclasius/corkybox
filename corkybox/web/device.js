'use strict';
// Baladeur : moteur audio, fenêtre complète, mini écran et choix du CD.
// La musique continue fenêtre réduite ou rangée : seul `stopAudio` l'arrête.
(() => {
  const $ = (id) => document.getElementById(id);
  const asList = (value) => (Array.isArray(value) ? value : []);
  const two = (value) => String(value).padStart(2, '0');
  const clock = (value) => (Number.isFinite(value) ? `${two(Math.floor(value / 60))}:${two(Math.floor(value % 60))}` : '--:--');

  function post(name, data) {
    if (typeof window.GetParentResourceName !== 'function') return;
    fetch(`https://${window.GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data || {}) })
      .catch(() => {});
  }

  // Préférences et reprise gardées sur l'ordinateur du joueur.
  const store = {
    read(key, fallback) {
      try { return JSON.parse(localStorage.getItem(`corkybox:${key}`)) ?? fallback; } catch { return fallback; }
    },
    write(key, value) { localStorage.setItem(`corkybox:${key}`, JSON.stringify(value)); },
  };
  const prefs = { volume: 0.8, mute: false, repeat: 'none', shuffle: false, ...store.read('player', {}) };
  const savePrefs = () => store.write('player', prefs);

  const LIST_MAX = 0;   // pistes en menu déroulant : le boîtier reste compact
  let cd = null;        // CD inséré tel que le serveur l'a décrit
  let available = [];   // CD de l'inventaire, baladeur vide
  let track = 0;        // piste affichée (à partir de 0)
  let audio = null;
  let loaded = -1;      // piste chargée dans `audio`
  let waiting = null;   // demande d'adresse en cours : { index, at, play }
  let resumeAt = 0;
  let playing = false;
  let savedAt = 0;
  let asking = null;    // envoi différé : des appuis rapides ne demandent qu'une piste

  const tracks = () => (cd ? asList(cd.tracks) : []);

  // Casque sur la tête : baladeur ouvert ou réduit, ou écoute en cours (pause comprise).
  let worn = false;
  let session = false;
  function updateWear() {
    const on = session || !$('device').hidden || !$('mini').hidden;
    if (worn === on) return;
    worn = on;
    post('device:wear', { on });
  }
  function wear(listening) {
    session = listening;
    updateWear();
  }

  function setPlaying(value) {
    if (playing === value) return;
    playing = value;
    post('device:playing', { playing });
  }

  function remember() {
    if (!cd) return;
    const at = audio && loaded === track ? audio.currentTime : resumeAt;
    store.write(`resume:${cd.serial}`, { track, at });
  }

  function stopAudio() {
    if (audio) {
      audio.pause();
      audio.removeAttribute('src');
      audio.load(); // libère le fichier, sinon la lecture suivante peut rester bloquée
      audio = null;
    }
    loaded = -1;
    waiting = null;
    clearTimeout(asking);
    setPlaying(false);
  }

  function message(text) {
    $('deviceMessage').textContent = text || '';
    $('deviceMessage').classList.toggle('error', Boolean(text));
  }

  // Écran, mini écran et état des touches.
  function refresh() {
    const total = tracks().length;
    const current = audio && loaded === track;
    const time = current ? audio.currentTime : resumeAt;
    const duration = current ? audio.duration : NaN;
    const state = !cd ? 'VIDE' : playing ? 'LECTURE' : time > 0 ? 'PAUSE' : 'ARRÊT';

    $('lcdState').textContent = state;
    $('disc').classList.toggle('spin', playing);
    $('lcdTitle').textContent = cd ? tracks()[track] : 'AUCUN CD';
    $('lcdArtist').textContent = cd ? `${cd.title} — ${cd.artist}${cd.explicit ? ' · [E]' : ''}` : '';
    $('lcdTrack').textContent = cd ? `TRK ${two(track + 1)}/${two(total)}` : '';
    $('lcdTime').textContent = cd ? `${clock(time)} / ${clock(duration)}` : '';
    if (document.activeElement !== $('seek')) $('seek').value = duration > 0 ? Math.round((time / duration) * 1000) : 0;
    $('seek').disabled = !(duration > 0);

    $('keyPlay').textContent = playing ? '❚❚' : '▶\uFE0E';
    $('keyPlay').title = playing ? 'Pause' : 'Lecture';
    $('keyPrevious').disabled = !cd;
    $('keyNext').disabled = !cd || (total < 2 && prefs.repeat === 'none');
    $('modeRepeat').textContent = { none: 'Répéter : non', track: 'Répéter : piste', album: 'Répéter : CD' }[prefs.repeat];
    $('modeRepeat').classList.toggle('on', prefs.repeat !== 'none');
    $('modeShuffle').classList.toggle('on', prefs.shuffle);
    $('modeMute').textContent = prefs.mute ? '🔇' : '🔊';
    $('modeMute').classList.toggle('muted', prefs.mute);
    $('playerVolume').value = Math.round(prefs.volume * 100);
    [...$('deviceTracks').children].forEach((row, index) => row.classList.toggle('current', index === track));
    if (document.activeElement !== $('pickTrack')) $('pickTrack').value = String(track);

    $('miniState').textContent = cd ? `${playing ? '▶' : '❚❚'} TRK ${two(track + 1)}/${two(total)}` : 'BALADEUR';
    $('miniTime').textContent = cd ? clock(time) : '';
    $('miniTitle').textContent = cd ? `${tracks()[track]} — ${cd.artist}` : 'Aucun CD';
    $('miniProgress').value = duration > 0 ? Math.round((time / duration) * 1000) : 0;
    $('miniPlay').textContent = playing ? '❚❚' : '▶\uFE0E';
    for (const id of ['miniPrevious', 'miniPlay', 'miniNext']) $(id).disabled = !cd;
    if (document.activeElement !== $('miniVolume')) $('miniVolume').value = Math.round(prefs.volume * 100);
  }

  // Demande l'adresse de la piste au serveur, qui vérifie le baladeur et le CD.
  function load(index, at = 0, play = true) {
    stopAudio();
    track = index;
    resumeAt = at;
    waiting = { index, at, play };
    message('');
    asking = setTimeout(() => post('device:source', { position: index + 1 }), 300);
    refresh();
  }

  function onSource(ok, result) {
    if (!waiting) return;
    if (!ok) { waiting = null; message(result); refresh(); return; }
    if (result.position !== waiting.index + 1 || !cd || result.cdSerial !== cd.serial) return;
    const { index, at, play } = waiting;
    waiting = null;
    window.CorkyPreview.stop();
    const element = new Audio();
    audio = element;
    loaded = index;
    element.volume = prefs.volume;
    element.muted = prefs.mute;
    element.addEventListener('loadedmetadata', () => {
      if (audio !== element) return;
      if (at > 0 && at < element.duration - 1) element.currentTime = at;
      refresh();
    });
    element.addEventListener('timeupdate', () => {
      if (audio !== element) return;
      if (Date.now() - savedAt > 3000) { savedAt = Date.now(); remember(); }
      refresh();
    });
    element.addEventListener('ended', () => { if (audio === element) finished(); });
    element.addEventListener('error', () => {
      if (audio !== element) return;
      stopAudio();
      message('Cette piste n\'est plus disponible.');
      wear(false);
      post('device:error', { position: index + 1 });
      refresh();
    });
    element.src = result.file ? `audio/${result.file}` : result.url;
    if (play) resume(); else refresh();
  }

  function resume() {
    if (!cd) return;
    if (waiting) { waiting.play = true; return; }
    if (!audio || loaded !== track) { load(track, resumeAt); return; }
    window.CorkyPreview.stop();
    setPlaying(true);
    wear(true);
    audio.play().catch(() => { setPlaying(false); refresh(); });
    refresh();
  }

  function pause() {
    if (waiting) waiting.play = false;
    if (audio) audio.pause();
    setPlaying(false);
    remember();
    refresh();
  }

  function stop() {
    stopAudio();
    wear(false);
    resumeAt = 0;
    remember();
    refresh();
  }

  // Une piste en cours de chargement compte comme en lecture.
  const listening = () => playing || Boolean(waiting?.play);
  const toggle = () => (listening() ? pause() : resume());

  // Piste suivante, ou -1 à la fin du CD sans répétition.
  function following() {
    const total = tracks().length;
    if (prefs.shuffle && total > 1) {
      const other = Math.floor(Math.random() * (total - 1));
      return other >= track ? other + 1 : other;
    }
    if (track + 1 < total) return track + 1;
    return prefs.repeat === 'album' ? 0 : -1;
  }

  function next() {
    if (!cd) return;
    const index = following();
    load(index < 0 ? 0 : index, 0, listening());
  }

  function previous() {
    if (!cd) return;
    const time = audio ? audio.currentTime : resumeAt;
    load(time > 3 || track === 0 ? track : track - 1, 0, listening());
  }

  function finished() {
    if (prefs.repeat === 'track') { audio.currentTime = 0; resume(); return; }
    const index = following();
    if (index < 0) { track = 0; stop(); return; }
    load(index);
  }

  const coverUrl = (value) => {
    const name = String(value).match(/^library:(\w+)$/);
    return name ? `covers/${name[1]}.svg` : value;
  };

  function node(tag, text) {
    const element = document.createElement(tag);
    if (text !== undefined) element.textContent = text;
    return element;
  }

  // Jaquette du CD choisi dans la liste.
  function showPick() {
    const entry = available.find((item) => String(item.slot) === $('pickCd').value);
    if (entry) $('pickCover').src = coverUrl(entry.cover);
  }

  // Le serveur décrit le contenu du baladeur : nouveau CD, même CD ou vide.
  function apply(state) {
    const incoming = state.cd || null;
    available = asList(state.available);
    if (!incoming || !cd || incoming.serial !== cd.serial) {
      stopAudio();
      wear(false);
      cd = incoming;
      const saved = cd ? store.read(`resume:${cd.serial}`, {}) : {};
      track = Number.isInteger(saved.track) && saved.track < tracks().length ? saved.track : 0;
      resumeAt = Number.isFinite(saved.at) ? saved.at : 0;
    } else {
      cd = incoming;
    }

    $('disc').classList.toggle('empty', !cd);
    $('discCover').hidden = !cd;
    // Baladeur vide : seulement le choix du CD, un clic sur la jaquette l'insère.
    for (const id of ['disc', 'deviceKeys', 'deviceModes', 'deviceTracks', 'lcdTimes', 'seek']) $(id).hidden = !cd;
    $('deviceShelf').hidden = Boolean(cd);
    $('deviceTracks').replaceChildren(...tracks().map((title, index) => {
      const row = node('li');
      const select = node('button', `${two(index + 1)} · ${title}`);
      select.type = 'button';
      select.addEventListener('click', () => load(index));
      row.append(select);
      return row;
    }));
    const long = tracks().length > LIST_MAX;
    $('deviceTracks').hidden = !cd || long;
    $('pickTrack').hidden = !long;
    $('pickTrack').replaceChildren(...tracks().map((title, index) =>
      new Option(`${two(index + 1)} · ${title}`, String(index))));
    $('pickCd').replaceChildren(...available.map((entry) =>
      new Option(`${entry.title} — ${entry.artist}`, String(entry.slot))));
    $('devicePick').hidden = !available.length;
    $('noCd').hidden = Boolean(available.length);
    $('pickInsert').disabled = false;
    showPick();
    $('keyEject').disabled = !cd;
    refresh();
  }

  function view(mode) {
    $('device').hidden = mode !== 'open';
    $('mini').hidden = mode !== 'mini';
    if (mode !== 'mini') $('mini').classList.remove('grab');
    else refresh();
    updateWear();
  }

  // Fenêtre quittée : réduite en mini écran, ou fermée.
  function leave(mode) {
    if ($('device').hidden) return;
    view(mode);
    post('device:close');
  }

  // La croix coupe tout : la position est gardée pour reprendre plus tard.
  $('deviceClose').addEventListener('click', () => {
    if (audio && loaded === track) resumeAt = audio.currentTime;
    remember();
    stopAudio();
    wear(false);
    refresh();
    leave('none');
  });
  $('deviceReduce').addEventListener('click', () => leave('mini'));
  $('keyPlay').addEventListener('click', toggle);
  $('pickCd').addEventListener('change', showPick);
  $('pickTrack').addEventListener('change', () => {
    const index = Number($('pickTrack').value);
    $('pickTrack').blur();
    load(index);
  });
  $('pickInsert').addEventListener('click', () => {
    $('pickInsert').disabled = true;
    post('device:insert', { cdSlot: Number($('pickCd').value) });
  });
  $('keyStop').addEventListener('click', stop);
  $('keyPrevious').addEventListener('click', previous);
  $('keyNext').addEventListener('click', next);
  $('keyEject').addEventListener('click', () => { stop(); post('device:eject'); });
  $('modeRepeat').addEventListener('click', () => {
    prefs.repeat = { none: 'track', track: 'album', album: 'none' }[prefs.repeat];
    savePrefs();
    refresh();
  });
  $('modeShuffle').addEventListener('click', () => { prefs.shuffle = !prefs.shuffle; savePrefs(); refresh(); });
  $('modeMute').addEventListener('click', () => {
    prefs.mute = !prefs.mute;
    if (audio) audio.muted = prefs.mute;
    savePrefs();
    refresh();
  });
  function setVolume(slider) {
    prefs.volume = slider.value / 100;
    prefs.mute = false;
    if (audio) { audio.volume = prefs.volume; audio.muted = false; }
    savePrefs();
    refresh();
  }
  for (const id of ['playerVolume', 'miniVolume']) $(id).addEventListener('input', () => setVolume($(id)));

  // Mini écran en main.
  function ungrab() {
    if (!$('mini').classList.contains('grab')) return;
    $('mini').classList.remove('grab');
    post('device:ungrab');
  }
  $('miniPrevious').addEventListener('click', previous);
  $('miniPlay').addEventListener('click', toggle);
  $('miniNext').addEventListener('click', next);
  $('miniExpand').addEventListener('click', () => post('device:expand'));
  $('seek').addEventListener('change', () => {
    if (audio && audio.duration > 0) audio.currentTime = ($('seek').value / 1000) * audio.duration;
    $('seek').blur();
    remember();
  });
  window.addEventListener('keydown', (event) => { if (event.key === 'Escape') { leave('mini'); ungrab(); } });
  // L'aperçu d'un disquaire met le baladeur en pause.
  window.addEventListener('corkybox:preview', () => { if (playing) pause(); });

  window.addEventListener('message', ({ data }) => {
    switch (data?.action) {
      case 'device:open':
        view('open');
        message('');
        apply(data.state);
        break;
      case 'device:update':
        if (data.ok) { message(''); apply(data.result); }
        else { message(data.result); apply({ cd, available }); }
        break;
      case 'device:source': onSource(data.ok, data.result); break;
      case 'device:reduce': view('mini'); break;
      case 'device:grab':
        if ($('mini').hidden) break;
        $('mini').classList.add('grab');
        post('device:grab');
        break;
      case 'device:ungrab': $('mini').classList.remove('grab'); break;
      case 'device:halt': if (cd) remember(); stopAudio(); wear(false); view('none'); break;
      case 'device:toggle':
        if (!cd) break;
        toggle();
        if ($('device').hidden) view('mini');
        break;
      case 'device:next':
        if (!cd || !listening()) break;
        next();
        break;
      default:
    }
  });
})();
