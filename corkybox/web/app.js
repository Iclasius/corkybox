'use strict';
// Interface d'administration. Tout texte venant du serveur est inséré avec textContent.
(() => {
  const $ = (id) => document.getElementById(id);
  const form = $('form');
  const fields = form.elements;
  let state = { locations: [], canManage: false, defaults: null };
  let editing = null;
  let removing = null;

  const inGame = typeof window.GetParentResourceName === 'function';

  function post(name, data) {
    if (!inGame) return;
    fetch(`https://${window.GetParentResourceName()}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data || {}),
    }).catch(() => showMessage('Le jeu ne répond pas.', false));
  }

  function showMessage(text, ok) {
    $('message').textContent = text || '';
    $('message').classList.toggle('error', ok === false);
  }

  // Dessins originaux d'aide au choix (ce ne sont pas les images du jeu).
  const ART = {
    note: 'M9 17V5l11-2v12M9 17a3 3 0 1 1-3-3 3 3 0 0 1 3 3zm11-2a3 3 0 1 1-3-3 3 3 0 0 1 3 3z',
    mic: 'M9 6a3 3 0 0 1 6 0v6a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3M8 21h8',
    disco: 'M12 2v4M12 6a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM5 13h14M12 6c-4 4-4 10 0 14 4-4 4-10 0-14',
    glass: 'M5 4h14l-7 8zM12 12v8M8 20h8',
    film: 'M4 5h16v14H4zM8 5v14M16 5v14M4 9h4M4 15h4M16 9h4M16 15h4',
    book: 'M12 6C9 4 5 4 3 5v14c2-1 6-1 9 1 3-2 7-2 9-1V5c-2-1-6-1-9 1zM12 6v14',
  };

  function icon(art) {
    const ns = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    const path = document.createElementNS(ns, 'path');
    path.setAttribute('d', ART[art] || ART.note);
    svg.append(path);
    return svg;
  }

  // Galerie des PNJ, remplie seulement quand on l'ouvre. Le champ « Modèle » reste libre.
  function markPed() {
    for (const element of $('pedList').children) {
      element.setAttribute('aria-pressed', String(element.dataset.model === fields.model.value.trim().toLowerCase()));
    }
  }

  function renderPeds() {
    if (!$('pedPicker').open) return;
    const search = $('pedSearch').value.trim().toLowerCase().replace(/ /g, '_');
    const category = $('pedCategory').value;
    const found = (window.CORKY_PEDS?.models || []).filter(([name, index]) => (category === '' || String(index) === category) && name.includes(search));
    $('pedList').replaceChildren(...found.map(([name]) => {
      const element = document.createElement('button');
      element.type = 'button';
      element.dataset.model = name;
      element.title = name;
      const image = document.createElement('img');
      image.loading = 'lazy';
      image.alt = '';
      image.src = `https://docs.fivem.net/peds/${name}.webp`;
      image.addEventListener('error', () => image.remove());
      const label = document.createElement('small');
      label.textContent = name;
      element.append(image, label);
      element.addEventListener('click', () => {
        fields.model.value = name;
        markPed();
      });
      return element;
    }));
    markPed();
  }

  function initPeds() {
    const all = new Option('Toutes les catégories', '');
    $('pedCategory').replaceChildren(all, ...(window.CORKY_PEDS?.categories || []).map((name, index) => new Option(name, String(index))));
    $('pedPicker').addEventListener('toggle', renderPeds);
    $('pedSearch').addEventListener('input', renderPeds);
    $('pedCategory').addEventListener('change', renderPeds);
    $('pedSearch').addEventListener('keydown', (event) => { if (event.key === 'Enter') event.preventDefault(); });
    fields.model.addEventListener('input', markPed);
  }

  // Liste complète : les aperçus viennent de la documentation FiveM, rien n'est copié dans la ressource.
  function renderAllIcons() {
    const search = $('iconSearch').value.trim().toLowerCase().replace(/ /g, '_');
    const found = (window.CORKY_BLIPS || []).filter(([sprite, name]) => sprite > 0 && (!search || name.includes(search) || String(sprite) === search));
    $('allIcons').replaceChildren(...found.map(([sprite, name, gif]) => {
      const element = document.createElement('button');
      element.type = 'button';
      element.dataset.sprite = String(sprite);
      element.title = `${sprite} · ${name}`;
      const image = document.createElement('img');
      image.loading = 'lazy';
      image.alt = '';
      image.src = `https://docs.fivem.net/blips/radar_${name}.${gif ? 'gif' : 'png'}`;
      image.addEventListener('error', () => image.remove());
      const number = document.createElement('small');
      number.textContent = sprite;
      element.append(image, number);
      element.addEventListener('click', () => {
        fields.blipSprite.value = sprite;
        markIcon();
      });
      return element;
    }));
    markIcon();
  }

  function markIcon() {
    for (const element of [...$('icons').children, ...$('allIcons').children]) {
      element.setAttribute('aria-pressed', String(element.dataset.sprite === fields.blipSprite.value));
    }
    preview();
  }

  function renderIcons() {
    const icons = Array.isArray(state.icons) ? state.icons : [];
    $('icons').replaceChildren(...icons.map((entry) => {
      const element = document.createElement('button');
      element.type = 'button';
      element.dataset.sprite = String(entry.sprite);
      const name = document.createElement('small');
      name.textContent = entry.name;
      element.append(icon(entry.art), name);
      element.addEventListener('click', () => {
        fields.blipSprite.value = entry.sprite;
        markIcon();
      });
      return element;
    }));
    markIcon();
  }

  // Couleurs de repère : les plus courantes en pastilles, toutes dans le menu dépliant.
  const COLORS = window.CORKY_BLIP_COLORS || [];
  const COMMON = [2, 3, 1, 27, 5, 4];
  const previews = new Map(); // images des icônes déjà chargées

  function colorButton(color) {
    const element = document.createElement('button');
    element.type = 'button';
    element.title = `Couleur n° ${color}`;
    element.setAttribute('aria-label', element.title);
    element.dataset.color = String(color);
    element.style.setProperty('--swatch', COLORS[color]);
    element.addEventListener('click', () => { fields.blipColor.value = color; markSwatch(); });
    return element;
  }

  function markSwatch() {
    for (const element of [...$('swatches').children, ...$('allColors').children]) {
      element.setAttribute('aria-pressed', String(element.dataset.color === String(fields.blipColor.value)));
    }
    preview();
  }

  // Aperçu immédiat : l'icône choisie, teintée comme le repère, avant d'enregistrer.
  function preview() {
    const color = COLORS[Number(fields.blipColor.value)] || COLORS[0];
    form.style.setProperty('--blip', color);
    const canvas = $('blipCanvas');
    const context = canvas.getContext('2d');
    context.clearRect(0, 0, canvas.width, canvas.height);
    const entry = (window.CORKY_BLIPS || []).find(([sprite]) => String(sprite) === String(fields.blipSprite.value));
    if (!entry) return;
    const [, name, gif] = entry;
    const address = `https://docs.fivem.net/blips/radar_${name}.${gif ? 'gif' : 'png'}`;
    let image = previews.get(address);
    if (!image) {
      image = new Image();
      previews.set(address, image);
      image.addEventListener('load', preview);
      image.src = address;
    }
    if (!image.complete || !image.naturalWidth) return;
    const scale = Math.min(canvas.width / image.naturalWidth, canvas.height / image.naturalHeight);
    const width = image.naturalWidth * scale;
    const height = image.naturalHeight * scale;
    const draw = () => context.drawImage(image, (canvas.width - width) / 2, (canvas.height - height) / 2, width, height);
    context.globalCompositeOperation = 'source-over';
    context.filter = 'invert(1)'; // l'image de référence est noire : en jeu, la forme est claire puis teintée
    draw();
    context.filter = 'none';
    context.globalCompositeOperation = 'multiply'; // le clair prend la couleur, le contour reste sombre
    context.fillStyle = color;
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.globalCompositeOperation = 'destination-in'; // on ne garde que la forme de l'icône
    draw();
    context.globalCompositeOperation = 'source-over';
  }

  $('swatches').replaceChildren(...COMMON.map(colorButton));
  $('allColors').replaceChildren(...COLORS.map((shade, color) => colorButton(color)));
  fields.blipColor.addEventListener('input', markSwatch);

  function applyDefaults() {
    const defaults = state.defaults && state.defaults[fields.kind.value];
    if (!defaults) return;
    for (const key of ['model', 'scenario', 'blipSprite', 'blipColor']) fields[key].value = defaults[key];
    markIcon();
    markPed();
    markSwatch();
  }

  function resetForm() {
    editing = null;
    form.reset();
    fields.kind.disabled = false;
    applyDefaults();
    $('formTitle').textContent = 'Nouvel établissement';
    $('submit').textContent = 'Créer à ma position';
    $('cancel').hidden = true;
    $('moveRow').hidden = true;
  }

  function edit(location) {
    editing = location.id;
    for (const key of ['kind', 'name', 'model', 'scenario', 'heading', 'blipSprite', 'blipColor']) {
      fields[key].value = location[key];
    }
    fields.heading.value = Math.round(location.heading * 10) / 10;
    fields.blip.checked = location.blip;
    markSwatch();
    markIcon();
    markPed();
    fields.move.checked = false;
    fields.kind.disabled = true;
    $('formTitle').textContent = `Modifier « ${location.name} »`;
    $('submit').textContent = 'Enregistrer';
    $('cancel').hidden = false;
    $('moveRow').hidden = false;
  }

  function button(label, onClick, className) {
    const element = document.createElement('button');
    element.type = 'button';
    element.textContent = label;
    element.disabled = !state.canManage;
    if (className) element.className = className;
    element.addEventListener('click', onClick);
    return element;
  }

  function renderList() {
    const items = (state.locations || []).map((location) => {
      const item = document.createElement('li');
      if (editing === location.id) item.className = 'current';
      const text = document.createElement('span');
      text.textContent = location.name;
      const detail = document.createElement('small');
      detail.textContent = `${location.kind === 'shop' ? 'Disquaire' : 'Studio'} n° ${location.id}`;
      text.append(detail);

      const actions = document.createElement('span');
      actions.className = 'actions';
      const confirming = removing === location.id;
      actions.append(
        button('Modifier', () => { edit(location); renderList(); }),
        button(confirming ? 'Confirmer ?' : 'Retirer', () => {
          if (!confirming) {
            removing = location.id;
            renderList();
            return;
          }
          removing = null;
          post('remove', { id: location.id });
        }, 'danger'),
      );
      item.append(text, actions);
      return item;
    });
    $('list').replaceChildren(...items);
    $('empty').hidden = items.length > 0;
    $('submit').disabled = !state.canManage;
  }

  // Prix : saisis ici, contrôlés et enregistrés par le serveur.
  const prices = $('prices').elements;
  const AMOUNTS = ['perTrack', 'single', 'ep', 'album', 'playerPrice', 'commissionPercent', 'creationFeePerTrack', 'restockFeePerUnit'];

  const LIMITS = ['publishCooldownMinutes', 'publishPerDay']; // « Tout gratuit » n'y touche pas

  function showMode() {
    for (const element of $('prices').querySelectorAll('[data-mode]')) element.hidden = element.dataset.mode !== prices.mode.value;
  }

  function fillPrices() {
    if (!state.prices) return;
    prices.mode.value = state.prices.mode;
    for (const name of [...AMOUNTS, ...LIMITS]) prices[name].value = state.prices[name];
    for (const element of prices) element.disabled = !state.canPrice;
    showMode();
  }

  function sendPrices() {
    const values = { mode: prices.mode.value };
    for (const name of [...AMOUNTS, ...LIMITS]) values[name] = prices[name].value === '' ? null : Number(prices[name].value);
    showMessage('Envoi…', true);
    post('prices', { values });
  }

  prices.mode.addEventListener('change', showMode);
  $('prices').addEventListener('submit', (event) => { event.preventDefault(); sendPrices(); });
  $('pricesFree').addEventListener('click', () => {
    for (const name of AMOUNTS) prices[name].value = 0;
    sendPrices();
  });
  $('pricesReset').addEventListener('click', () => { showMessage('Envoi…', true); post('prices', { values: false }); });

  function update(next) {
    // Une liste Lua vide arrive sous forme d'objet ou de tableau vide.
    state = { ...next, locations: Array.isArray(next.locations) ? next.locations : [] };
    renderList();
    fillPrices();
  }

  function close() {
    $('admin').hidden = true;
  }

  window.addEventListener('message', ({ data }) => {
    if (!data) return;
    if (data.action === 'open') {
      removing = null;
      update(data.state);
      renderIcons();
      $('iconSearch').value = '';
      renderAllIcons();
      resetForm();
      showMessage(state.canManage ? '' : 'Consultation seule : modification réservée aux super-admins.', true);
      $('admin').hidden = false;
      fields.name.focus();
    } else if (data.action === 'result') {
      removing = null;
      update(data.state);
      showMessage(data.state.message, data.state.ok);
      if (data.state.ok) resetForm();
    } else if (data.action === 'close') {
      close();
    }
  });

  function requestClose() {
    close();
    post('close');
  }

  $('close').addEventListener('click', requestClose);
  $('cancel').addEventListener('click', resetForm);
  fields.kind.addEventListener('change', applyDefaults);
  initPeds();
  fields.blipSprite.addEventListener('input', markIcon);
  $('iconSearch').addEventListener('input', renderAllIcons);
  // Entrée dans la recherche ne doit pas enregistrer l'établissement.
  $('iconSearch').addEventListener('keydown', (event) => { if (event.key === 'Enter') event.preventDefault(); });
  document.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && !$('admin').hidden) requestClose();
  });

  form.addEventListener('submit', (event) => {
    event.preventDefault();
    const data = {
      kind: fields.kind.value,
      name: fields.name.value,
      model: fields.model.value.trim(),
      scenario: fields.scenario.value.trim(),
      heading: fields.heading.value,
      blipSprite: fields.blipSprite.value,
      blipColor: fields.blipColor.value,
      blip: fields.blip.checked,
    };
    showMessage('Envoi…', true);
    if (editing === null) post('create', data);
    else post('update', { ...data, id: editing, move: fields.move.checked });
  });
})();
