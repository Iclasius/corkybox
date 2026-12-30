'use strict';
// Panier, achat et recettes. Les montants affichés sont indicatifs : le serveur recalcule tout.
window.CorkyCart = (() => {
  const $ = (id) => document.getElementById(id);
  const { api, message, node, button, list, show } = window.CorkyShop;
  let state = null;
  let items = []; // { id (0 = baladeur), title, price, quantity }

  const total = () => items.reduce((sum, item) => sum + item.price * item.quantity, 0);
  const count = () => items.reduce((sum, item) => sum + item.quantity, 0);
  const max = () => state.maxPerLine || 10;

  function badge() {
    $('tabs').querySelector('[data-tab="cart"]').textContent = count() ? `Panier (${count()})` : 'Panier';
  }

  function add(id, title, price) {
    const line = items.find((item) => item.id === id);
    if (line) {
      if (line.quantity >= max()) { message(`Maximum ${max()} exemplaires par article.`, false); return; }
      line.quantity += 1;
      line.price = price;
    } else {
      items.push({ id, title, price, quantity: 1 });
    }
    badge();
    message(`« ${title} » ajouté au panier. Ouvrez « Panier » pour payer.`, true);
  }

  function accountSelect() {
    const select = node('select');
    select.setAttribute('aria-label', 'Moyen de paiement');
    select.append(new Option('Espèces', 'cash'), new Option('Banque', 'bank'));
    return select;
  }

  // Après un refus, les prix sont relus : le joueur voit le montant à jour avant de repayer.
  async function reprice() {
    for (const item of items) {
      if (!item.id) continue;
      const reply = await api('detail', { id: item.id });
      if (reply.ok) item.price = reply.result.price;
    }
  }

  async function pay(account, payButton) {
    payButton.disabled = true;
    const requestId = `${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
    const reply = await api('buy', {
      requestId, account, total: total(), items: items.map(({ id, quantity }) => ({ id, quantity })),
    });
    if (reply.ok) items = [];
    else await reprice();
    render();
    message(reply.ok ? reply.result.message : reply.result, reply.ok);
  }

  function render() {
    badge();
    if (!items.length) {
      $('cart').replaceChildren(node('p', 'Votre panier est vide. Choisissez un CD dans le catalogue.'),
        button('Voir le catalogue', () => show('catalogue')));
      return;
    }
    const rows = items.map((item) => {
      const row = node('div', undefined, 'offer');
      const change = (step) => {
        item.quantity = Math.min(max(), item.quantity + step);
        if (item.quantity < 1) items = items.filter((other) => other !== item);
        render();
      };
      row.append(node('strong', item.title), button('−', () => change(-1)), node('span', String(item.quantity)),
        button('+', () => change(1)), node('span', `${item.price * item.quantity} $`),
        button('Retirer', () => change(-item.quantity)));
      return row;
    });
    const account = accountSelect();
    const foot = node('div', undefined, 'offer');
    const payButton = button(`Payer ${total()} $`, () => pay(account.value, payButton));
    foot.append(node('strong', `Total : ${total()} $`), account, payButton);
    $('cart').replaceChildren(...rows, foot);
  }

  function balanceRow(entry, here) {
    const row = node('div', undefined, 'offer');
    const available = Number(entry.available);
    row.append(node('strong', entry.name), node('span', `À retirer : ${available} $`),
      node('small', `gagné au total : ${entry.total} $`));
    if (entry.frozen === true || entry.frozen === 1) { row.append(node('span', 'Recettes gelées')); return row; }
    if (!here) { row.append(node('small', 'Retrait sur place uniquement.')); return row; }
    if (available <= 0) return row;
    const amount = node('input');
    amount.type = 'number';
    amount.min = 1;
    amount.max = available;
    amount.value = available;
    amount.setAttribute('aria-label', 'Montant à retirer');
    const account = accountSelect();
    const take = button('Retirer', async () => {
      take.disabled = true;
      const reply = await api('withdraw', { account: account.value, amount: Number(amount.value) });
      await loadRevenue();
      message(reply.ok ? reply.result.message : reply.result, reply.ok);
    });
    row.append(amount, account, take);
    return row;
  }

  const filters = { albumId: '', shopId: '', days: '' };

  function filterSelect(name, label, values) {
    const select = node('select');
    select.setAttribute('aria-label', label);
    select.append(new Option(label, ''), ...values.map(([value, text]) => new Option(text, value)));
    select.value = filters[name];
    select.addEventListener('change', () => { filters[name] = select.value; loadRevenue(); });
    return select;
  }

  async function loadRevenue() {
    const reply = await api('revenue', Object.fromEntries(Object.entries(filters)
      .filter(([, value]) => value !== '').map(([name, value]) => [name, Number(value)])));
    if (!reply.ok) { message(reply.result, false); return; }
    const balances = list(reply.result.balances)
      .map((entry) => balanceRow(entry, entry.shopId === reply.result.shopId));
    const sales = list(reply.result.sales).map((sale) =>
      node('li', `${sale.date} · ${sale.shop} · ${sale.quantity} × ${sale.title} · ${sale.revenue} $`));
    const history = node('ul');
    history.append(...sales);
    const paid = node('ul');
    paid.append(...list(reply.result.withdrawals).map((entry) => node('li',
      `${entry.date} · ${entry.shop} · ${entry.amount} $ · ${entry.account === 'bank' ? 'banque' : 'espèces'}`
      + `${entry.state === 'paid' ? '' : ' · à vérifier par le staff'}`)));
    const bar = node('div', undefined, 'offer');
    bar.append(
      filterSelect('albumId', 'Tous les disques',
        list(reply.result.stats?.discs).map((disc) => [disc.albumId, disc.title])),
      filterSelect('shopId', 'Tous les disquaires',
        list(reply.result.balances).map((entry) => [entry.shopId, entry.name])),
      filterSelect('days', 'Toutes les dates', [[1, '24 heures'], [7, '7 jours'], [30, '30 jours']]),
    );
    const profit = reply.result.profit;
    $('revenue').replaceChildren(node('h2', 'Mes recettes'),
      ...(balances.length ? balances : [node('p', 'Aucune vente pour le moment.')]),
      ...(profit ? [node('p', `Recettes cumulées : ${profit.revenue} $ · Frais payés : ${profit.costs} $ · `
        + `Bénéfice : ${profit.profit} $`)] : []),
      ...window.CorkySocial.stats(reply.result.stats),
      node('h2', 'Historique'), bar,
      node('h3', 'Ventes'), sales.length ? history : node('p', 'Aucune vente.'),
      node('h3', 'Retraits'), list(reply.result.withdrawals).length ? paid : node('p', 'Aucun retrait.'));
  }

  return {
    // Un panier ne vaut que chez le disquaire où il a été rempli.
    setup(next) {
      if (!state || state.location.id !== next.location.id) items = [];
      state = next;
      badge();
    },
    add,
    render,
    loadRevenue,
  };
})();
