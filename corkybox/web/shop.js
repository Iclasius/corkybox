'use strict';
// Catalogue et « Mes créations ». Tout texte reçu est inséré avec textContent.
window.CorkyShop = (() => {
  const $ = (id) => document.getElementById(id);
  const inGame = typeof window.GetParentResourceName === 'function';
  const list = (value) => (Array.isArray(value) ? value : []);
  const TYPES = { single: 'Single', ep: 'EP', album: 'Album' };
  const filters = $('filters').elements;
  let state = null;
  let page = 1;
  let listRequest = 0;

  function message(text, ok) {
    // Répété près du bouton « Publier » : le haut de la fenêtre est hors de vue en bas du formulaire.
    for (const id of ['shopMessage', 'saveMessage']) {
      $(id).textContent = text || '';
      $(id).classList.toggle('error', ok === false);
    }
  }

  // Demande au serveur ; renvoie { ok, result }.
  async function api(action, data) {
    if (!inGame) return window.CorkyMock ? window.CorkyMock(action, data) : { ok: false, result: 'Hors jeu.' };
    try {
      const response = await fetch(`https://${window.GetParentResourceName()}/api`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({ action, data: data || {} }),
      });
      return await response.json();
    } catch (error) {
      return { ok: false, result: 'Le jeu ne répond pas.' };
    }
  }

  function node(tag, text, className) {
    const element = document.createElement(tag);
    if (text !== undefined) element.textContent = text;
    if (className) element.className = className;
    return element;
  }

  function button(label, onClick) {
    const element = node('button', label);
    element.type = 'button';
    element.addEventListener('click', onClick);
    return element;
  }

  function options(select, values, first) {
    const items = values.map(([value, label]) => new Option(label, value));
    if (first) items.unshift(new Option(first, ''));
    select.replaceChildren(...items);
  }

  const coverUrl = (cover) => (cover.startsWith('library:') ? `covers/${cover.slice(8)}.svg` : cover);

  function image(cover, alt) {
    const element = node('img', undefined, 'cover');
    element.alt = alt;
    element.loading = 'lazy';
    element.addEventListener('error', () => { element.src = 'covers/vinyle.svg'; }, { once: true });
    element.src = coverUrl(cover);
    return element;
  }

  const price = (amount) => `${amount} $`;
  const stockText = (album) => {
    if (album.demo) return 'Démonstration · non vendu';
    if (!album.inStock) return 'Indisponible';
    return album.stock === undefined || album.stock === null ? price(album.price) : `${price(album.price)} · ${album.stock} en stock`;
  };

  function card(album) {
    const element = button('', () => showDetail(album));
    element.className = album.inStock || album.demo ? 'card' : 'card soldout';
    const title = node('span', album.title, 'title');
    if (album.explicit) title.append(' ', node('span', 'Paroles crues', 'badge'));
    element.append(image(album.cover, ''), title, node('small', `${album.artist} · ${TYPES[album.type]}`, 'artist'));
    const social = window.CorkySocial.summaryText(album);
    if (social) element.append(node('small', social, 'stars'));
    element.append(node('span', stockText(album), 'price'));
    return element;
  }

  async function loadList() {
    if (state.location.kind !== 'shop') return;
    const request = ++listRequest;
    const data = { page, inStock: filters.inStock.checked };
    for (const name of ['search', 'genre', 'type', 'year', 'explicit', 'sort']) data[name] = filters[name].value;
    const reply = await api('list', data);
    if (request !== listRequest) return;
    if (!reply.ok) { message(reply.result, false); return; }
    const items = list(reply.result.items);
    const filtered = data.search || data.genre || data.type || data.year || data.explicit || data.inStock;
    const demo = page === 1 && !filtered ? list(state.demo) : [];
    $('grid').replaceChildren(...items.map(card), ...demo.map(card));
    if (!items.length && !demo.length) $('grid').replaceChildren(node('p', 'Aucun CD ne correspond.'));
    $('pageInfo').textContent = `Page ${reply.result.page} / ${reply.result.pages} · ${reply.result.total} CD`;
    $('previous').disabled = reply.result.page <= 1;
    $('next').disabled = reply.result.page >= reply.result.pages;
  }

  function closeDetail() {
    window.CorkyPreview.stop();
    $('detail').hidden = true;
    for (const id of ['grid', 'filters', 'pager']) $(id).hidden = false;
    $('playerSale').hidden = !state.canSell;
  }

  async function preview(album, position) {
    const title = `${album.title} · ${album.tracks[position - 1]?.title || ''} (aperçu)`;
    let address;
    if (album.demo) {
      address = `audio/${album.tracks[position - 1].file}`;
    } else {
      const reply = await api('preview', { id: album.id, position });
      if (!reply.ok) { message(reply.result, false); return; }
      address = reply.result.file ? `audio/${reply.result.file}` : reply.result.url;
    }
    message('Chargement de l\'aperçu…', true);
    window.CorkyPreview.play(address, state.previewSeconds, (ok) => {
      message(ok ? `Aperçu (${state.previewSeconds} s au plus)` : 'Cette piste n\'est plus disponible.', ok);
    }, 1 / 3, title); // départ fixe au tiers : le même extrait à chaque écoute
  }

  function reportRow(album) {
    const row = node('div', undefined, 'offer');
    const reason = node('select');
    reason.setAttribute('aria-label', 'Motif du signalement');
    options(reason, ['Contenu offensant', 'Droits d\'auteur', 'Image inappropriée', 'Son illisible ou trompeur', 'Autre']
      .map((value) => [value, value]));
    const send = button('Signaler ce disque', async () => {
      send.disabled = true;
      const reply = await api('report', { id: album.id, reason: reason.value });
      message(reply.ok ? reply.result.message : reply.result, reply.ok);
    });
    row.append(reason, send);
    return row;
  }

  async function showDetail(summary) {
    let album = summary;
    if (!summary.demo) {
      const reply = await api('detail', { id: summary.id });
      if (!reply.ok) { message(reply.result, false); return; }
      album = reply.result;
    }
    const sheet = node('div', undefined, 'sheet');
    const info = node('div');
    info.append(node('h2', album.title), node('p', album.artist),
      node('p', [TYPES[album.type], album.genre, album.year, album.label].filter(Boolean).join(' · ')),
      node('p', stockText(album), 'price'));
    if (album.explicit) info.append(node('span', 'Paroles crues', 'badge'));
    for (const text of [album.description, album.other]) if (text) info.append(node('p', text));
    const social = window.CorkySocial;
    if (!album.demo) {
      if (social.summaryText(album)) info.append(node('p', social.summaryText(album)));
      info.append(social.favoriteButton(album));
    }
    const tracks = node('ol', undefined, 'tracklist');
    for (const [index, track] of list(album.tracks).entries()) {
      const length = track.duration ? ` (${Math.floor(track.duration / 60)}:${String(track.duration % 60).padStart(2, '0')})` : '';
      const item = node('li');
      item.append(node('span', `${track.title}${length}`));
      item.append(button('Aperçu', () => preview(album, track.position || index + 1)));
      tracks.append(item);
    }
    if (state.canSell && !album.demo && album.inStock) {
      const add = button(`Ajouter au panier · ${price(album.price)}`,
        () => window.CorkyCart.add(album.id, album.title, album.price));
      add.className = 'buy';
      info.append(add);
    }
    info.append(button('Retour au catalogue', () => { closeDetail(); message(''); }));
    const side = node('div', undefined, 'side');
    side.append(tracks);
    const below = node('div', undefined, 'below');
    if (!album.demo) {
      const others = social.sameArtist(album, showDetail);
      if (others) below.append(others);
      below.append(social.reviews(album, () => showDetail(album)), reportRow(album));
    }
    const cover = image(album.cover, `Pochette de ${album.title}`);
    cover.title = 'Voir la pochette en grand';
    cover.addEventListener('click', () => {
      $('coverZoomImage').src = cover.src;
      $('coverZoom').hidden = false;
    });
    sheet.append(cover, info, side);
    $('detail').replaceChildren(sheet, below);
    $('detail').hidden = false;
    for (const id of ['grid', 'filters', 'pager', 'playerSale']) $(id).hidden = true;
  }

  // Une ligne de distribution par disquaire.
  function offerRow(album, shop) {
    const offer = list(album.offers).find((entry) => entry.shopId === shop.id);
    const row = node('div', undefined, 'offer');
    const mode = node('select');
    mode.setAttribute('aria-label', 'Type de stock');
    options(mode, [['unlimited', 'Illimité'], ['limited', 'Limité']]);
    mode.value = offer ? offer.stockMode : 'unlimited';
    const quantity = node('input');
    quantity.type = 'number';
    quantity.min = 0;
    quantity.setAttribute('aria-label', 'Quantité');
    quantity.value = offer ? offer.quantity : 10;
    const sync = () => { quantity.disabled = mode.value !== 'limited'; };
    mode.addEventListener('change', sync);
    sync();
    const send = async (visible) => {
      const reply = await api('offer', {
        id: album.id, shopId: shop.id, visible, stockMode: mode.value, quantity: Number(quantity.value),
      });
      if (reply.ok) await loadMine();
      message(reply.ok ? reply.result.message : reply.result, reply.ok);
    };
    const onSale = Boolean(offer && offer.visible);
    row.append(node('strong', shop.name), node('span', onSale ? 'En vente' : 'Pas en vente'), mode, quantity,
      button(onSale ? 'Enregistrer' : 'Mettre en vente', () => send(true)));
    if (onSale) row.append(button('Retirer', () => send(false)));
    return row;
  }

  // Deux clics pour supprimer : les boîtes de confirmation ne fonctionnent pas en jeu.
  function deleteButton(album) {
    let timer = null;
    const element = button('Supprimer', async () => {
      if (!timer) {
        element.textContent = 'Confirmer la suppression';
        timer = setTimeout(() => { timer = null; element.textContent = 'Supprimer'; }, 4000);
        return;
      }
      clearTimeout(timer);
      element.disabled = true;
      const reply = await api('delete', { id: album.id });
      if (reply.ok) await loadMine();
      else element.disabled = false;
      message(reply.ok ? reply.result.message : reply.result, reply.ok);
    });
    element.className = 'danger';
    return element;
  }

  async function loadMine() {
    const reply = await api('mine');
    if (!reply.ok) { message(reply.result, false); return; }
    const albums = list(reply.result.albums).map((album) => {
      const box = node('article', undefined, 'mine');
      const head = node('header');
      const title = node('div');
      title.append(node('h2', album.title),
        node('small', `${album.artist} · ${TYPES[album.type]} · ${album.trackCount} piste(s) · version ${album.version}`));
      head.append(image(album.cover, ''), title, button('Modifier', () => window.CorkyEditor.edit(album.id)),
        deleteButton(album));
      if (album.copyAvailable) {
        head.append(button('Recevoir mon CD', async () => {
          const reply = await api('copy', { id: album.id });
          if (reply.ok) await loadMine();
          message(reply.ok ? reply.result.message : reply.result, reply.ok);
        }));
      }
      box.append(head, ...list(state.shops).map((shop) => offerRow(album, shop)));
      return box;
    });
    $('mine').replaceChildren(...(albums.length ? albums : [node('p', 'Vous n\'avez encore publié aucun disque.')]));
  }

  function show(tab) {
    window.CorkyPreview.stop();
    for (const element of document.querySelectorAll('#shop .tab')) element.hidden = element.id !== `tab-${tab}`;
    for (const element of $('tabs').children) element.setAttribute('aria-current', String(element.dataset.tab === tab));
    message('');
    if (tab === 'catalogue') { closeDetail(); loadList(); }
    if (tab === 'mine') loadMine();
    if (tab === 'cart') window.CorkyCart.render();
    if (tab === 'revenue') window.CorkyCart.loadRevenue();
    if (tab === 'ranking') window.CorkySocial.loadRanking();
    if (tab === 'library') window.CorkySocial.loadLibrary();
  }

  function open(next) {
    state = next;
    page = 1;
    $('filters').reset();
    options(filters.genre, list(state.allGenres || state.genres).map((genre) => [genre, genre]), 'Tous les genres');
    $('shopName').textContent = state.location.kind === 'shop' ? `Disquaire — ${state.location.name}` : state.location.name;
    const isShop = state.location.kind === 'shop';
    for (const element of $('tabs').children) {
      const tab = element.dataset.tab;
      if (tab === 'catalogue' || tab === 'ranking' || tab === 'library') element.hidden = !isShop;
      else if (tab === 'cart') element.hidden = !isShop || !state.canSell;
      else if (tab === 'revenue') element.hidden = !isShop && !state.canCreate;
      else element.hidden = !state.canCreate;
    }
    window.CorkyCart.setup(state);
    $('playerSale').hidden = !state.canSell;
    $('buyPlayer').textContent = `Ajouter un baladeur au panier · ${price(state.playerPrice)}`;
    window.CorkyEditor.setup(state);
    $('shop').hidden = false;
    if (isShop) show('catalogue');
    else if (state.canCreate) show('mine');
    else {
      for (const element of document.querySelectorAll('#shop .tab')) element.hidden = true;
      message('Vous n\'avez pas l\'autorisation de publier.', false);
    }
  }

  function close(notify) {
    $('coverZoom').hidden = true;
    if ($('shop').hidden) return;
    window.CorkyPreview.stop();
    $('shop').hidden = true;
    if (notify && inGame) {
      fetch(`https://${window.GetParentResourceName()}/shop:close`, { method: 'POST', body: '{}' }).catch(() => {});
    }
  }

  // Depuis un classement ou les favoris : la fiche s'affiche dans l'onglet catalogue.
  async function openAlbum(summary) {
    show('catalogue');
    await showDetail(summary);
  }

  for (const element of $('tabs').children) {
    element.addEventListener('click', () => {
      if (element.dataset.tab === 'editor') window.CorkyEditor.reset();
      show(element.dataset.tab);
    });
  }
  let debounce = null;
  $('filters').addEventListener('input', () => {
    clearTimeout(debounce);
    debounce = setTimeout(() => { page = 1; loadList(); }, 350);
  });
  $('filters').addEventListener('submit', (event) => event.preventDefault());
  $('previous').addEventListener('click', () => { page -= 1; loadList(); });
  $('next').addEventListener('click', () => { page += 1; loadList(); });
  $('shopClose').addEventListener('click', () => close(true));
  $('buyPlayer').addEventListener('click', () => window.CorkyCart.add(0, 'Baladeur', state.playerPrice));
  $('coverZoom').addEventListener('click', () => { $('coverZoom').hidden = true; });
  document.addEventListener('keydown', (event) => {
    if (event.key !== 'Escape') return;
    if (!$('coverZoom').hidden) { $('coverZoom').hidden = true; return; } // Échap ferme d'abord la pochette
    close(true);
  });
  window.addEventListener('message', ({ data }) => {
    if (!data) return;
    if (data.action === 'shop:open') open(data.state);
    else if (data.action === 'shop:close') close(false);
  });

  return { api, message, show, openAlbum, node, button, options, coverUrl, list };
})();
