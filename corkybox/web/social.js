'use strict';
// Favoris, avis, classements, historique d'achats et statistiques de ventes.
window.CorkySocial = (() => {
  const $ = (id) => document.getElementById(id);
  const { api, message, node, button, list, options } = window.CorkyShop;
  const stars = (value) => '★★★★★'.slice(0, Math.round(value)) + '☆☆☆☆☆'.slice(Math.round(value));
  let rankingRequest = 0;

  function summaryText(album) {
    const parts = [];
    if (album.ratingCount) parts.push(`${stars(album.rating)} (${album.ratingCount})`);
    if (album.sales) parts.push(`${album.sales} vendu${album.sales > 1 ? 's' : ''}`);
    return parts.join(' · ');
  }

  async function send(action, data, refresh) {
    const reply = await api(action, data);
    if (reply.ok && refresh) await refresh();
    message(reply.ok ? reply.result.message : reply.result, reply.ok);
  }

  function favoriteButton(album) {
    let on = album.favorite;
    const label = () => (on ? '♥ Dans vos favoris' : '♡ Ajouter aux favoris');
    const element = button(label(), async () => {
      const reply = await api('favorite', { id: album.id, on: !on });
      if (reply.ok) { on = !on; element.textContent = label(); }
      message(reply.ok ? reply.result.message : reply.result, reply.ok);
    });
    return element;
  }

  function reviewForm(album, refresh) {
    const mine = album.myReview;
    const form = node('div', undefined, 'review-form');
    const note = node('select');
    note.setAttribute('aria-label', 'Note');
    options(note, [5, 4, 3, 2, 1].map((value) => [value, stars(value)]));
    note.value = mine ? mine.stars : 5;
    const comment = node('input');
    comment.maxLength = 200;
    comment.placeholder = 'Votre avis (facultatif)';
    comment.setAttribute('aria-label', 'Votre avis');
    comment.value = mine ? mine.comment : '';
    form.append(note, comment, button(mine ? 'Modifier mon avis' : 'Publier mon avis',
      () => send('review', { id: album.id, stars: Number(note.value), comment: comment.value }, refresh)));
    return form;
  }

  // Partie « avis » de la fiche. refresh relit la fiche.
  function reviews(album, refresh) {
    const box = node('section', undefined, 'reviews');
    box.append(node('h3', album.ratingCount
      ? `Avis des utilisateurs · ${Number(album.rating).toFixed(1)} / 5 (${album.ratingCount})` : 'Avis des utilisateurs'));
    box.append(album.canReview ? reviewForm(album, refresh)
      : node('small', 'Seuls les acheteurs de ce disque peuvent le noter.'));
    for (const review of list(album.reviews)) {
      const line = node('div', undefined, 'review');
      line.append(node('strong', stars(review.stars)), node('span', `${review.author} · ${review.date}`));
      if (review.comment) line.append(node('p', review.comment));
      line.append(review.mine
        ? button('Retirer mon avis', () => send('reviewDelete', { id: review.id }, refresh))
        : button('Signaler', (event) => { event.target.disabled = true; send('reviewReport', { id: review.id }); }));
      box.append(line);
    }
    return box;
  }

  function sameArtist(album, open) {
    const others = list(album.sameArtist);
    if (!others.length) return null;
    const box = node('section');
    box.append(node('h3', 'Du même artiste'), ...others.map((other) => button(other.title, () => open(other))));
    return box;
  }

  async function loadRanking() {
    const form = $('rankingFilters').elements;
    const request = ++rankingRequest;
    const by = form.by.value;
    const reply = await api('ranking', { period: form.period.value, by, explicit: form.explicit.value });
    if (request !== rankingRequest) return;
    if (!reply.ok) { message(reply.result, false); return; }
    const rows = list(reply.result.items).map((item, index) => {
      const row = node('div', undefined, 'offer');
      const score = by === 'rating' ? `${stars(item.score)} ${Number(item.score).toFixed(1)}` : `${item.score} vendu(s)`;
      row.append(node('span', `${index + 1}.`), node('strong', `${item.title} — ${item.artist}`), node('span', score),
        button('Voir', () => window.CorkyShop.openAlbum(item)));
      return row;
    });
    $('ranking').replaceChildren(...(rows.length ? rows
      : [node('p', by === 'rating' ? 'Aucune note pour le moment.' : 'Aucune vente pour le moment.')]));
  }

  async function loadLibrary() {
    const reply = await api('library');
    if (!reply.ok) { message(reply.result, false); return; }
    const favorites = list(reply.result.favorites).map((entry) => {
      const row = node('div', undefined, 'offer');
      row.append(node('strong', `${entry.title} — ${entry.artist}`),
        entry.here ? button('Voir', () => window.CorkyShop.openAlbum(entry)) : node('small', 'Pas en vente ici'),
        button('Retirer', () => send('favorite', { id: entry.id, on: false }, loadLibrary)));
      return row;
    });
    const purchases = list(reply.result.purchases).map((entry) =>
      node('li', `${entry.date} · ${entry.shop} · ${entry.quantity} × ${entry.title} · ${entry.amount} $`));
    const history = node('ul');
    history.append(...purchases);
    $('library').replaceChildren(node('h2', 'Mes favoris'),
      ...(favorites.length ? favorites : [node('p', 'Aucun favori. Ajoutez-en depuis la fiche d\'un disque.')]),
      node('h2', 'Mes achats'), purchases.length ? history : node('p', 'Aucun achat pour le moment.'));
  }

  // Bloc ajouté à l'onglet « Recettes ».
  function stats(data) {
    if (!data || !list(data.discs).length) return [];
    const periods = node('div', undefined, 'offer');
    for (const [key, label] of [['day', '24 heures'], ['week', '7 jours'], ['month', '30 jours']]) {
      const value = data.periods[key];
      periods.append(node('span', `${label} : ${value.count} vendu(s), ${value.amount} $`));
    }
    const days = list(data.days);
    const top = Math.max(1, ...days);
    const chart = node('div', undefined, 'bars');
    days.forEach((count, index) => {
      const bar = node('div');
      const ago = days.length - 1 - index;
      bar.style.height = `${Math.max(2, (count / top) * 100)}%`;
      bar.title = `${ago ? `il y a ${ago} j` : 'dernières 24 h'} : ${count}`;
      chart.append(bar);
    });
    const discs = node('ul');
    discs.append(...list(data.discs).map((disc) =>
      node('li', `${disc.title} · ${disc.quantity} exemplaire(s) · ${disc.revenue} $`)));
    return [node('h2', 'Statistiques'), periods, node('small', `Exemplaires vendus par jour, 14 jours (max ${top})`),
      chart, node('h3', 'Par disque'), discs];
  }

  $('rankingFilters').addEventListener('change', loadRanking);
  $('rankingFilters').addEventListener('submit', (event) => event.preventDefault());

  return { summaryText, favoriteButton, reviews, sameArtist, loadRanking, loadLibrary, stats };
})();
