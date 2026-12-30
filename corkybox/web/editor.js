'use strict';
// Formulaire de création et de modification d'un album.
window.CorkyEditor = (() => {
  const { api, message, show, node, button, options, coverUrl, list } = window.CorkyShop;
  const $ = (id) => document.getElementById(id);
  const form = $('album');
  const fields = form.elements;
  let state = null;
  let tracks = [];
  let editing = null; // { id, versionId }

  const emptyTrack = () => ({
    title: '', sourceType: state.allowsUrl ? 'url' : 'library', sourceRef: '', duration: null,
  });

  const CUSTOM = '__custom'; // entrée « écrire mon genre » de la liste
  function showCustomGenre() {
    $('customGenreRow').hidden = fields.genre.value !== CUSTOM;
  }

  function summary() {
    const count = tracks.length;
    const type = count <= state.types.single ? 'single' : count <= state.types.ep ? 'ep' : 'album';
    const label = { single: 'Single', ep: 'EP', album: 'Album' }[type];
    const amount = state.price.mode === 'track' ? state.price.perTrack * count : state.price.flat[type];
    $('summary').textContent = `${label} · ${count} piste(s) · prix de vente fixé par le serveur : ${amount} $`
      + (state.creationFeePerTrack ? ` · frais de publication : ${state.creationFeePerTrack * count} $ (banque)` : '');
    $('addTrack').disabled = count >= state.maxTracks;
  }

  function move(index, step) {
    const [track] = tracks.splice(index, 1);
    tracks.splice(index + step, 0, track);
    render();
  }

  // Page de dépôt des fichiers ; en jeu, `openUrl` ouvre le navigateur habituel de l'utilisateur.
  const uploadPage = () => String(state.uploadPage || '');
  const canUpload = () => list(state.audioDomains).length > 0 && uploadPage().startsWith('https://');
  function openUpload() {
    if (window.invokeNative) window.invokeNative('openUrl', uploadPage());
    else window.open(uploadPage(), '_blank', 'noopener');
  }

  function test(track, status) {
    const address = track.sourceRef.trim();
    if (!address.startsWith('https://')) { status.textContent = 'Le lien doit commencer par https://'; return; }
    status.textContent = 'Vérification du lien…';
    window.CorkyPreview.play(address, state.previewSeconds, (ok, duration) => {
      track.duration = ok ? duration : null;
      status.textContent = ok ? `Lien valide ✓${duration ? ` (${duration} s)` : ''}`
        : 'Lien illisible. Ouvrez-le dans votre navigateur : s\'il ne joue rien, renvoyez le fichier.';
    });
  }

  // Une piste se suffit à elle-même : titre, envoi du fichier, lien à coller, écoute.
  function trackRow(track, index) {
    const item = node('li');
    const head = node('div', undefined, 'track-head');
    head.append(node('strong', `Piste ${index + 1}`));
    if (tracks.length > 1) {
      const up = button('↑', () => move(index, -1));
      up.title = 'Monter';
      up.disabled = index === 0;
      const down = button('↓', () => move(index, 1));
      down.title = 'Descendre';
      down.disabled = index === tracks.length - 1;
      head.append(up, down, button('Retirer', () => { tracks.splice(index, 1); render(); }));
    }
    const title = node('input');
    title.maxLength = 80;
    title.placeholder = 'Titre de la piste';
    title.setAttribute('aria-label', `Titre de la piste ${index + 1}`);
    title.value = track.title;
    title.addEventListener('input', () => { track.title = title.value; });
    item.append(head, title);

    // Le choix de la source n'apparaît que si le serveur propose aussi ses propres musiques.
    const library = list(state.library);
    if (state.allowsUrl && library.length) {
      const kind = node('select');
      kind.setAttribute('aria-label', 'Origine de la musique');
      options(kind, [['url', 'Ma musique'], ['library', 'Musiques du serveur']]);
      kind.value = track.sourceType;
      kind.addEventListener('change', () => {
        track.sourceType = kind.value;
        track.sourceRef = '';
        track.duration = null;
        render();
      });
      item.append(kind);
    }

    if (track.sourceType === 'library') {
      const choice = node('select');
      choice.setAttribute('aria-label', 'Musique du serveur');
      options(choice, library.map((entry) => [entry.id, entry.title]), 'Choisir une musique');
      choice.value = track.sourceRef;
      choice.addEventListener('change', () => { track.sourceRef = choice.value; });
      item.append(choice);
      return item;
    }

    let step = 0;
    const number = () => ['①', '②', '③'][step++];
    if (canUpload()) {
      item.append(button(`${number()} Envoyer mon MP3`, openUpload, 'send'),
        node('small', 'Sur la page qui s\'ouvre, glissez votre fichier puis copiez le lien obtenu.'));
    }
    const link = node('input');
    link.maxLength = 500;
    link.placeholder = 'Cliquez ici puis Ctrl+V';
    link.value = track.sourceRef;
    const linkLabel = node('label', `${number()} Coller le lien ici`);
    linkLabel.append(link);
    const status = node('small', track.duration ? `Lien valide ✓ (${track.duration} s)` : '', 'track-status');
    link.addEventListener('input', () => { track.sourceRef = link.value; track.duration = null; status.textContent = ''; });
    // Un lien collé est vérifié tout de suite, ce qui remplit aussi la durée.
    link.addEventListener('paste', () => setTimeout(() => { track.sourceRef = link.value; test(track, status); }, 0));
    item.append(linkLabel, button(`${number()} Écouter`, () => test(track, status)), status);
    return item;
  }

  function render() {
    window.CorkyPreview.stop();
    $('tracks').replaceChildren(...tracks.map(trackRow));
    summary();
  }

  function updateCover() {
    const url = fields.coverUrl.value.trim();
    $('coverPreview').src = url.startsWith('https://') ? url : coverUrl(`library:${fields.coverLibrary.value}`);
  }

  function reset() {
    editing = null;
    form.reset();
    fields.year.value = new Date().getFullYear();
    showCustomGenre();
    tracks = [emptyTrack()];
    $('save').textContent = 'Publier';
    updateCover();
    render();
  }

  function setup(next) {
    state = next;
    options(fields.genre, [...list(state.genres).map((genre) => [genre, genre]), [CUSTOM, '✎ Écrire mon genre…']]);
    options(fields.coverLibrary, list(state.covers).map((name) => [name, name]));
    const domains = list(state.audioDomains);
    if (domains.length) $('sourceHelp').textContent = '';
    else if (list(state.library).length) $('sourceHelp').textContent = 'Choisissez dans la bibliothèque du serveur.';
    else $('sourceHelp').textContent = 'Aucune source audio n\'est configurée sur ce serveur : publication impossible pour l\'instant.';
    $('coverUrlRow').hidden = !state.allowsImageUrl;
    $('uploadImage').hidden = !state.allowsImageUrl || !uploadPage().startsWith('https://');
    $('uploadImage').onclick = openUpload;
    reset();
  }

  async function edit(id) {
    const reply = await api('edit', { id });
    if (!reply.ok) { message(reply.result, false); return; }
    const album = reply.result;
    reset();
    editing = { id: album.id, versionId: album.versionId };
    for (const name of ['title', 'artist', 'label', 'year', 'description', 'other']) fields[name].value = album[name];
    const listed = list(state.genres).includes(album.genre);
    fields.genre.value = listed ? album.genre : CUSTOM;
    fields.customGenre.value = listed ? '' : album.genre;
    showCustomGenre();
    fields.explicit.checked = album.explicit;
    if (album.cover.startsWith('library:')) fields.coverLibrary.value = album.cover.slice(8);
    else fields.coverUrl.value = album.cover;
    tracks = list(album.tracks).map((track) => ({ ...track }));
    $('save').textContent = 'Publier la nouvelle version';
    updateCover();
    render();
    show('editor');
    message('Les exemplaires déjà vendus gardent leur version.', true);
  }

  $('addTrack').addEventListener('click', () => { tracks.push(emptyTrack()); render(); });
  $('discard').addEventListener('click', reset);
  fields.genre.addEventListener('change', () => { showCustomGenre(); if (fields.genre.value === CUSTOM) fields.customGenre.focus(); });
  fields.coverLibrary.addEventListener('change', updateCover);
  fields.coverUrl.addEventListener('change', updateCover);

  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const url = fields.coverUrl.value.trim();
    const album = {
      explicit: fields.explicit.checked,
      year: Number(fields.year.value),
      cover: url || `library:${fields.coverLibrary.value}`,
      tracks: tracks.map((track) => ({ ...track, sourceRef: track.sourceRef.trim() })),
    };
    for (const name of ['title', 'artist', 'label', 'genre', 'description', 'other']) album[name] = fields[name].value;
    if (album.genre === CUSTOM) album.genre = fields.customGenre.value.trim();
    $('save').disabled = true;
    message('Vérification des sources…', true);
    const reply = await api('save', { album, ...(editing || {}) });
    $('save').disabled = false;
    if (!reply.ok) { message(reply.result, false); return; }
    reset();
    show('mine');
    message(`${reply.result.message} Choisissez maintenant où le vendre.`, true);
  });

  return { setup, reset, edit };
})();
