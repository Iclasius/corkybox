'use strict';
// Onglet Modération du menu admin. Tout texte reçu est inséré avec textContent.
(() => {
  const $ = (id) => document.getElementById(id);
  const list = (value) => (Array.isArray(value) ? value : []);
  const inGame = typeof window.GetParentResourceName === 'function';
  let rights = {};

  async function api(action, data) {
    if (!inGame) return window.CorkyStaffMock ? window.CorkyStaffMock(action, data) : { ok: false, result: 'Hors jeu.' };
    try {
      const response = await fetch(`https://${window.GetParentResourceName()}/staff`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({ action, data: data || {} }),
      });
      return await response.json();
    } catch (error) {
      return { ok: false, result: 'Le jeu ne répond pas.' };
    }
  }

  function message(text, ok) {
    $('message').textContent = text || '';
    $('message').classList.toggle('error', ok === false);
  }

  function node(tag, text, className) {
    const element = document.createElement(tag);
    if (text !== undefined) element.textContent = text;
    if (className) element.className = className;
    return element;
  }

  function button(label, onClick, className) {
    const element = node('button', label, className);
    element.type = 'button';
    element.addEventListener('click', onClick);
    return element;
  }

  // Deux clics pour les actions graves : les boîtes de confirmation ne fonctionnent pas en jeu.
  function confirmButton(label, onConfirm) {
    let timer = null;
    const element = button(label, () => {
      if (!timer) {
        element.textContent = `Confirmer : ${label.toLowerCase()} ?`;
        timer = setTimeout(() => { timer = null; element.textContent = label; }, 4000);
        return;
      }
      clearTimeout(timer);
      timer = null;
      element.textContent = label;
      onConfirm();
    }, 'danger');
    return element;
  }

  function input(placeholder, type, value) {
    const element = node('input');
    element.type = type || 'text';
    element.placeholder = placeholder;
    element.setAttribute('aria-label', placeholder);
    if (value !== undefined) element.value = value;
    return element;
  }

  const row = (...children) => {
    const element = node('div', undefined, 'staff-row');
    element.append(...children);
    return element;
  };

  const body = () => $('staffBody');
  const show = (...children) => body().replaceChildren(...children);

  // Envoie une modification, affiche la réponse puis relit la vue.
  async function act(action, data, refresh) {
    const reply = await api(action, data);
    if (reply.ok && refresh) await refresh();
    message(reply.ok ? reply.result.message : reply.result, reply.ok);
  }

  async function read(action, data) {
    const reply = await api(action, data);
    if (!reply.ok) { message(reply.result, false); return null; }
    return reply.result;
  }

  // Suppressions rapides depuis les listes : le disque entier, ou seulement son image.
  function removals(albumId, refresh, { image = true, disc = true } = {}) {
    const buttons = [];
    if (image && rights.moderate) {
      buttons.push(confirmButton('Supprimer l\'image', () => act('cover.remove', { id: albumId }, refresh)));
    }
    if (disc && rights.delete) {
      buttons.push(confirmButton('Supprimer le disque', () => act('album.delete', { id: albumId }, refresh)));
    }
    return buttons;
  }

  async function reports() {
    const result = await read('reports');
    if (!result) return;
    const rows = list(result.reports).map((report) => row(
      node('span', `${report.date} · « ${report.title || 'disque retiré'} » ${report.artist || ''} · ${report.reason}`, 'grow'),
      button('Voir le disque', () => album(report.albumId)),
      button('Classer', () => act('report.close', { id: report.id }, reports)),
      ...removals(report.albumId, reports),
    ));
    show(...(rows.length ? rows : [node('p', 'Aucun signalement en attente.')]));
  }

  async function reviews() {
    const result = await read('reviews');
    if (!result) return;
    const rows = list(result.reviews).map((review) => row(
      node('span', `« ${review.title || 'disque retiré'} » · ${review.author} (${review.authorId}) · ${review.stars}/5`
        + ` · ${review.comment || 'sans commentaire'}`
        + `${Number(review.reports) ? ` · ${review.reports} signalement(s)` : ''}`, 'grow'),
      rights.moderate
        ? confirmButton('Retirer l\'avis', () => act('review.delete', { id: review.id }, reviews)) : '',
    ));
    show(...(rows.length ? rows : [node('p', 'Aucun avis.')]));
  }

  let search = '';
  async function albums() {
    const field = input('Titre, artiste, numéro ou identifiant du créateur', 'search', search);
    const go = () => { search = field.value.trim(); albums(); };
    field.addEventListener('keydown', (event) => { if (event.key === 'Enter') go(); });
    const result = await read('albums', { text: search });
    if (!result) return;
    const rows = list(result.albums).map((entry) => row(
      node('span', `n° ${entry.id} · ${entry.title} — ${entry.artist}`
        + `${Number(entry.suspended) ? ' · SUSPENDU' : ''}${Number(entry.removed) ? ' · retiré' : ''}`, 'grow'),
      button('Ouvrir', () => album(entry.id)),
      ...removals(entry.id, albums, {
        image: entry.cover !== 'library:vinyle',
        disc: !(Number(entry.removed) && Number(entry.suspended)), // déjà supprimé par le staff
      }),
    ));
    show(row(field, button('Chercher', go)), ...(rows.length ? rows : [node('p', 'Aucun disque.')]));
  }

  // Correction par le staff : publie une nouvelle version au nom du créateur.
  function editForm(entry, version) {
    const form = node('div', undefined, 'staff-edit');
    const title = input('Nom du CD', 'text', version.title);
    const artist = input('Artiste', 'text', version.artist);
    const description = input('Description', 'text', version.description);
    const cover = input('Pochette (library:vinyle ou adresse)', 'text', version.cover);
    const explicit = node('input');
    explicit.type = 'checkbox';
    explicit.checked = version.explicit;
    const explicitLabel = node('label', undefined, 'check');
    explicitLabel.append(explicit, ' Paroles crues');
    const label = input('Label', 'text', version.label);
    const other = input('Autres informations', 'text', version.other);
    const year = input('Année RP', 'number', version.year);
    const genre = node('select');
    genre.setAttribute('aria-label', 'Genre');
    // Un genre écrit à la main par le créateur reste proposé tel quel.
    genre.append(...[...new Set([...list(entry.genres), version.genre])].map((value) => new Option(value, value)));
    genre.value = version.genre;
    let tracks = list(version.tracks).map((track) => ({ ...track }));
    const trackBox = node('div');
    const draw = () => trackBox.replaceChildren(...tracks.map((track, index) => {
      const name = input('Titre de la piste', 'text', track.title);
      const source = input('Adresse ou identifiant de la source', 'text', track.sourceRef);
      name.addEventListener('input', () => { track.title = name.value; });
      source.addEventListener('input', () => {
        track.sourceRef = source.value.trim();
        track.sourceType = track.sourceRef.startsWith('https://') ? 'url' : 'library';
      });
      return row(node('span', `${index + 1}.`), name, source,
        button('Retirer', () => { tracks = tracks.filter((other) => other !== track); draw(); }));
    }));
    draw();
    form.append(node('h3', 'Corriger (nouvelle version)'), row(title, artist), description, cover, explicitLabel,
      row(label, genre, year), other, trackBox,
      button('Ajouter une piste', () => { tracks.push({ title: '', sourceRef: '', sourceType: 'url' }); draw(); }),
      button('Publier la correction', () => act('album.edit', {
        id: entry.id,
        versionId: version.id,
        album: {
          title: title.value, artist: artist.value, description: description.value, cover: cover.value.trim(),
          explicit: explicit.checked, label: label.value, other: other.value, year: Number(year.value),
          genre: genre.value, tracks,
        },
      }, () => album(entry.id))));
    return form;
  }

  async function album(albumId) {
    const entry = await read('album', { id: albumId });
    if (!entry) return;
    const again = () => album(albumId);
    const versions = list(entry.versions);
    const current = versions.find((version) => version.id === entry.versionId);
    const shown = current || versions[0];
    const reason = input('Motif (facultatif)');
    const actions = row(reason);
    if (rights.moderate) {
      actions.append(entry.suspended
        ? button('Réactiver', () => act('album.restore', { id: albumId, reason: reason.value }, again))
        : confirmButton('Suspendre', () => act('album.suspend', { id: albumId, reason: reason.value }, again)));
    }
    if (rights.delete) {
      actions.append(confirmButton(`Supprimer définitivement (${entry.copyCount} exemplaire(s) deviendront muets)`,
        () => act('album.delete', { id: albumId, reason: reason.value }, albums)));
    }

    const parts = [
      button('← Retour à la liste', albums),
      node('h2', `n° ${albumId} · ${shown.title} — ${shown.artist}`),
      node('p', `Créateur : ${entry.creator}${entry.suspended ? ' · SUSPENDU' : ''}`
        + `${current ? '' : ' · retiré par son créateur ou supprimé'}`),
      actions,
    ];
    if (shown.cover && !shown.cover.startsWith('library:')) parts.push(node('p', `Pochette : ${shown.cover}`, 'staff-small'));
    const image = node('img', undefined, 'staff-cover');
    image.alt = 'Pochette';
    image.src = shown.cover.startsWith('library:') ? `covers/${shown.cover.slice(8)}.svg` : shown.cover;
    parts.push(image);

    parts.push(node('h3', 'Versions et pistes'));
    for (const version of versions) {
      const head = row(node('strong', `Version ${version.number}${version.id === entry.versionId ? ' (en cours)' : ''}`
        + `${version.blocked ? ' · BLOQUÉE' : ''}`, 'grow'));
      if (rights.moderate) {
        head.append(button(version.blocked ? 'Débloquer' : 'Bloquer cette version',
          () => act(version.blocked ? 'version.unblock' : 'version.block', { id: albumId, versionId: version.id }, again)));
      }
      const tracks = node('ol', undefined, 'staff-small');
      for (const track of list(version.tracks)) tracks.append(node('li', `${track.title} · ${track.sourceRef}`));
      parts.push(head, tracks);
    }

    parts.push(node('h3', 'Stocks'));
    for (const shop of list(entry.shops)) {
      const stock = list(entry.stocks).find((item) => item.shopId === shop.id);
      const onSale = Boolean(stock && Number(stock.visible));
      const state = node('span', `${shop.name} : ${onSale ? 'en vente' : 'pas en vente'}`
        + `${stock ? ` · ${stock.stockMode === 'limited' ? `${stock.quantity} en stock` : 'illimité'}` : ''}`, 'grow');
      if (!rights.edit || !current) { parts.push(row(state)); continue; }
      const mode = node('select');
      mode.setAttribute('aria-label', 'Type de stock');
      mode.append(new Option('Illimité', 'unlimited'), new Option('Limité', 'limited'));
      mode.value = stock ? stock.stockMode : 'unlimited';
      const quantity = input('Quantité', 'number', stock ? stock.quantity : 0);
      const set = (visible) => act('stock.set', {
        id: albumId, shopId: shop.id, visible, stockMode: mode.value, quantity: Number(quantity.value),
        reason: reason.value,
      }, again);
      parts.push(row(state, mode, quantity, button(onSale ? 'Enregistrer' : 'Mettre en vente', () => set(true)),
        ...(onSale ? [button('Retirer', () => set(false))] : [])));
    }
    parts.push(node('h3', `Exemplaires (${entry.copyCount})`));
    parts.push(node('p', list(entry.copies).map((copy) => `${copy.serial} (${copy.state})`).join(', ') || 'Aucun.', 'staff-small'));
    if (rights.edit && current) parts.push(editForm(entry, current));
    show(...parts);
  }

  async function sanctions() {
    const result = await read('sanctions');
    if (!result) return;
    const who = input('Identifiant du créateur');
    const days = input('Jours (0 = définitif)', 'number', 7);
    const reason = input('Motif (facultatif)');
    const word = input('Mot à interdire');
    const words = row(...list(result.words).map((entry) =>
      button(`${entry} ✕`, () => act('word.remove', { word: entry }, sanctions))));
    show(node('h3', 'Interdire de publier'), row(who, days, reason, button('Interdire', () => act('sanction.add',
      { creator: who.value.trim(), days: Number(days.value), reason: reason.value }, sanctions))),
    ...list(result.sanctions).map((entry) => row(
      node('span', `${entry.creator} · ${entry.untilDate ? `jusqu'au ${entry.untilDate}` : 'définitif'} ${entry.reason}`, 'grow'),
      button('Lever', () => act('sanction.lift', { creator: entry.creator }, sanctions)))),
    node('h3', 'Mots interdits'), row(word, button('Ajouter', () => act('word.add', { word: word.value.trim() }, sanctions))),
    words);
  }

  async function money() {
    const result = await read('money');
    if (!result) return;
    const STATES = { pending: 'en cours', delivered: 'livrée', cancelled: 'annulée', refunded: 'remboursée', review: 'À VÉRIFIER' };
    const orders = list(result.orders).map((order) => {
      const line = row(node('span', `n° ${order.id} · ${order.date} · ${order.detail || ''} · ${order.total} $ `
        + `(${order.account === 'bank' ? 'banque' : 'espèces'}) · ${STATES[order.state] || order.state} · ${order.buyer}`, 'grow'));
      if (order.state === 'delivered' || order.state === 'review') {
        line.append(confirmButton('Rembourser', () => act('order.refund', { id: order.id }, money)));
      }
      return line;
    });
    const balances = list(result.balances).map((entry) => {
      const frozen = Number(entry.frozen) === 1 || entry.frozen === true;
      return row(node('span', `${entry.creator} · ${entry.name} · ${entry.available} $ à retirer `
        + `(${entry.total} $ au total)${frozen ? ' · GELÉ' : ''}`, 'grow'),
      button(frozen ? 'Dégeler' : 'Geler', () => act('balance.freeze',
        { creator: entry.creator, shopId: entry.shopId, frozen: !frozen }, money)));
    });
    show(node('h3', 'Dernières commandes'), ...(orders.length ? orders : [node('p', 'Aucune commande.')]),
      node('h3', 'Recettes des créateurs'), ...(balances.length ? balances : [node('p', 'Aucune recette.')]));
  }

  function items() {
    const target = input('Numéro de l\'utilisateur (ID serveur)', 'number');
    const albumId = input('Numéro du disque (0 = baladeur)', 'number');
    const serial = input('Numéro de série (CBCD-… ou CBP-…)');
    show(node('h3', 'Donner un objet'), row(target, albumId, button('Donner', () => act('give',
      { target: Number(target.value), albumId: Number(albumId.value) }))),
    node('h3', 'Annuler un objet précis'), row(serial, confirmButton('Détruire', () => act('destroy',
      { serial: serial.value.trim() }))));
  }

  let logFilter = '';
  let logPage = 1;
  const ACTIONS = {
    'staff.report.close': 'Signalement classé', 'staff.album.suspend': 'Disque suspendu',
    'staff.album.restore': 'Disque réactivé', 'staff.cover.remove': 'Image supprimée', 'staff.version.block': 'Version bloquée',
    'staff.version.unblock': 'Version débloquée', 'staff.album.edit': 'Disque corrigé',
    'staff.album.purge': 'Disque supprimé par le staff', 'staff.sanction.add': 'Interdiction de publier',
    'staff.sanction.lift': 'Interdiction levée', 'staff.word.add': 'Mot interdit ajouté',
    'staff.word.remove': 'Mot interdit retiré', 'staff.balance.freeze': 'Recettes gelées',
    'staff.balance.unfreeze': 'Recettes dégelées', 'staff.order.refund': 'Commande remboursée',
    'staff.item.give': 'Objet donné', 'staff.stock.set': 'Stock modifié', 'staff.item.destroy': 'Objet annulé', 'staff.review.delete': 'Avis retiré',
    'location.create': 'Emplacement créé', 'location.update': 'Emplacement modifié',
    'location.remove': 'Emplacement supprimé', 'prices.update': 'Prix et limites modifiés',
    'player.give': 'Baladeur donné', 'player.destroy': 'Baladeur détruit', 'access.denied': 'Accès refusé',
    'album.create': 'Disque créé', 'album.publish': 'Disque modifié', 'album.delete': 'Disque supprimé',
    'album.offer': 'Mise en vente modifiée', 'album.report': 'Disque signalé', 'review.save': 'Avis publié',
    'review.delete': 'Avis retiré par son auteur', 'review.report': 'Avis signalé', 'order.paid': 'Achat',
    'order.cancel': 'Achat annulé', 'order.review': 'Achat à vérifier', 'revenue.withdraw': 'Retrait d\'argent',
    'cd.insert': 'CD inséré', 'cd.eject': 'CD éjecté', 'cd.gift': 'CD offert', 'cd.lost': 'CD perdu',
    'track.error': 'Piste illisible',
  };

  let staffOnly = true;
  async function logs() {
    const field = input('Action, cible ou nom', 'search', logFilter);
    const go = () => { logFilter = field.value.trim(); logPage = 1; logs(); };
    field.addEventListener('keydown', (event) => { if (event.key === 'Enter') go(); });
    const scope = node('input');
    scope.type = 'checkbox';
    scope.checked = staffOnly;
    scope.addEventListener('change', () => { staffOnly = scope.checked; logPage = 1; logs(); });
    const scopeLabel = node('label', undefined, 'check');
    scopeLabel.append(scope, ' Modération seulement');
    const result = await read('logs', { text: logFilter, page: logPage, staffOnly });
    if (!result) return;
    const entries = list(result.logs);
    const table = node('table', undefined, 'journal');
    const head = node('tr');
    head.append(...['Date', 'Auteur', 'Action', 'Cible'].map((title) => node('th', title)));
    table.append(head, ...entries.map((entry) => {
      const line = node('tr');
      line.append(node('td', entry.date), node('td', entry.actor), node('td', ACTIONS[entry.action] || entry.action),
        node('td', [entry.target, entry.reason].filter(Boolean).join(' · ')));
      return line;
    }));
    show(node('h2', 'Journal d\'activité'), row(scopeLabel, field, button('Chercher', go)),
      entries.length ? table : node('p', 'Rien à afficher.'),
      row(button('◀ Précédent', () => { if (logPage > 1) { logPage -= 1; logs(); } }), node('span', `Page ${logPage}`),
        button('Suivant ▶', () => { if (entries.length === 30) { logPage += 1; logs(); } })));
  }

  const VIEWS = [
    ['reports', 'Signalements', reports, 'reports'], ['albums', 'Disques', albums, 'reports'],
    ['reviews', 'Avis', reviews, 'reports'],
    ['sanctions', 'Sanctions', sanctions, 'sanctions'], ['money', 'Argent', money, 'money'],
    ['items', 'Objets', items, 'items'], ['logs', 'Journal', logs, 'logs'],
  ];

  function panel(name) {
    $('tabPlaces').hidden = name !== 'places';
    $('tabStaff').hidden = name !== 'staff';
    for (const element of $('adminNav').children) element.setAttribute('aria-current', String(element.dataset.panel === name));
    message('');
  }

  function open(state) {
    rights = state.staff || {};
    $('adminNav').hidden = !rights.reports;
    $('staffNav').replaceChildren(...VIEWS.filter((view) => rights[view[3]]).map(([key, label, render]) => {
      const element = button(label, () => {
        for (const other of $('staffNav').children) other.setAttribute('aria-current', String(other === element));
        message('');
        render();
      });
      element.dataset.view = key;
      return element;
    }));
    show(node('p', 'Choisissez une rubrique.'));
    panel('places');
  }

  for (const element of $('adminNav').children) element.addEventListener('click', () => panel(element.dataset.panel));
  window.addEventListener('message', ({ data }) => { if (data?.action === 'open') open(data.state); });
})();
