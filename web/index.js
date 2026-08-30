/*
  qb-banking
  Author: Nerd Developer
  https://nerd-developer.com | discord.gg/987WJwwGmV

  Built for QBCore Framework
  https://github.com/qbcore-framework/qb-core
*/

const RESOURCE = typeof GetParentResourceName === 'function'
    ? GetParentResourceName()
    : 'qb-banking';

const NAV = [
    { id: 'overview', label: 'Overview', icon: 'building-columns', sub: 'Dashboard' },
    { id: 'bills', label: 'Bills', icon: 'receipt', sub: 'Invoices' },
    { id: 'history', label: 'History', icon: 'clock', sub: 'Transactions' },
    { id: 'stats', label: 'Stats', icon: 'chart-line', sub: 'Analytics' },
    { id: 'associates', label: 'Associates', icon: 'user-plus', sub: 'Members' },
    { id: 'accounts', label: 'Accounts', icon: 'credit-card', sub: 'Manage' },
];

const state = {
    open: false,
    surface: 'bank',
    section: 'overview',
    user: { name: 'Unknown', citizenid: '---' },
    currencySymbol: '$',
    cash: 0,
    bank: 0,
    accounts: [],
    selectedAccountId: null,
    recentTransactions: [],
    unpaidBills: [],
    weeklySummary: { totalReceived: 0, totalUsed: 0 },
    stats: { totalCount: 0, totalAmount: 0, transactionData: [] },
    atmPresets: { amounts: [100, 500, 1000, 2000, 5000, 10000] },
    busy: false,
    atmMode: 'withdraw',
    histFilter: 'all',
    toastTimer: null,
};

let modal = { open: false, onConfirm: null };
let tiltHandle = null;
let closeTimer = null;
let modalTimer = null;

/* ---------- helpers ---------- */

function isIncome(value) {
    return value === true || value === 1 || value === '1' || value === 'true';
}

function money(amount) {
    const n = Math.round(Number(amount) || 0);
    return state.currencySymbol + n.toLocaleString('en-US');
}

function signedMoney(amount, income) {
    const n = Math.round(Math.abs(Number(amount) || 0));
    return (income ? '+' : '−') + state.currencySymbol + n.toLocaleString('en-US');
}

function timeAgo(value) {
    if (value == null || value === '') return '';
    const date = value instanceof Date ? value : new Date(String(value).replace(' ', 'T'));
    if (isNaN(date.getTime())) return String(value);
    const s = (Date.now() - date.getTime()) / 1000;
    if (s < 60) return 'just now';
    if (s < 3600) return Math.floor(s / 60) + 'm ago';
    if (s < 86400) return Math.floor(s / 3600) + 'h ago';
    if (s < 7 * 86400) return Math.floor(s / 86400) + 'd ago';
    return date.toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
}

function initials(name) {
    const parts = String(name || 'Unknown').trim().split(/\s+/);
    if (parts.length === 1) return parts[0].slice(0, 2).toUpperCase();
    return (parts[0][0] + parts[parts.length - 1][0]).toUpperCase();
}

function icon(name, extra) {
    return `<i class="fa-solid fa-${name} ${extra || ''} svelte-1eqehiz" aria-hidden="true"></i>`;
}

function el(id) {
    return document.getElementById(id);
}

function nuiReadyPing() {
    nui('banking:ready', {});
}

function surfaceHost() {
    return document.querySelector(state.surface === 'atm' ? '.bk-atm' : '.bk-dash');
}

function portalIntoSurface(node) {
    const host = surfaceHost();
    if (host && node && node.parentElement !== host) host.appendChild(node);
}

function replayAnimation(node) {
    if (!node) return;
    node.style.animation = 'none';
    void node.offsetWidth;
    node.style.animation = '';
}

function attachTilt(node, options) {
    if (!node) return null;
    const s = Object.assign({
        baseTransform: '',
        perspective: 0,
        baseTiltX: 0,
        baseTiltY: 0,
        maxX: 2.5,
        maxY: 3,
        smoothing: 0.08,
        startDelay: 480,
    }, options || {});

    let raf = null;
    let delayTimer = null;
    let tracking = false;
    let curX = s.baseTiltX;
    let curY = s.baseTiltY;
    let targetX = curX;
    let targetY = curY;

    function compose(x, y) {
        const persp = s.perspective ? `perspective(${s.perspective}px) ` : '';
        const base = s.baseTransform ? `${s.baseTransform} ` : '';
        return `${base}${persp}rotateX(${x.toFixed(3)}deg) rotateY(${y.toFixed(3)}deg)`;
    }

    function tick() {
        const k = s.smoothing;
        curX += (targetX - curX) * k;
        curY += (targetY - curY) * k;
        node.style.transform = compose(curX, curY);
        raf = requestAnimationFrame(tick);
    }

    function onMove(event) {
        if (!tracking) return;
        const box = node.getBoundingClientRect();
        if (!box.width || !box.height) return;
        const nx = (event.clientX - box.left) / box.width;
        const ny = (event.clientY - box.top) / box.height;
        targetX = s.baseTiltX + (ny - 0.5) * -s.maxX;
        targetY = s.baseTiltY + (nx - 0.5) * s.maxY;
    }

    function onLeave() {
        targetX = s.baseTiltX;
        targetY = s.baseTiltY;
    }

    function start() {
        node.style.animation = 'none';
        tracking = true;
        targetX = s.baseTiltX;
        targetY = s.baseTiltY;
        node.addEventListener('mousemove', onMove);
        node.addEventListener('mouseleave', onLeave);
        raf = requestAnimationFrame(tick);
    }

    function stop() {
        tracking = false;
        if (raf) cancelAnimationFrame(raf);
        raf = null;
        if (delayTimer) clearTimeout(delayTimer);
        delayTimer = null;
        node.removeEventListener('mousemove', onMove);
        node.removeEventListener('mouseleave', onLeave);
        node.style.transform = '';
        node.style.animation = '';
    }

    if (s.startDelay > 0) delayTimer = setTimeout(start, s.startDelay);
    else start();

    return { destroy: stop };
}

function destroyTilt() {
    if (tiltHandle) {
        tiltHandle.destroy();
        tiltHandle = null;
    }
}

function startSurfaceTilt() {
    destroyTilt();
    const dash = document.querySelector('.bk-dash');
    const atm = document.querySelector('.bk-atm');
    if (dash) dash.classList.remove('closing');
    if (atm) atm.classList.remove('closing');
    el('bankStage').classList.remove('closing');
    el('atmStage').classList.remove('closing');

    if (state.surface === 'atm') {
        replayAnimation(atm);
        replayAnimation(el('atmStage').querySelector('.overlay-fade'));
        tiltHandle = attachTilt(atm, {
            baseTransform: 'translateY(-50%)',
            baseTiltX: 1.5,
            baseTiltY: -5,
            perspective: 1500,
            maxX: 2,
            maxY: 4,
            smoothing: 0.08,
            startDelay: 560,
        });
        return;
    }

    replayAnimation(dash);
    replayAnimation(el('bankStage').querySelector('.overlay-fade'));
    tiltHandle = attachTilt(dash, {
        baseTransform: 'translate(-50%, -50%)',
        perspective: 1500,
        maxX: 2.4,
        maxY: 3.2,
        smoothing: 0.08,
        startDelay: 520,
    });
}

function selectedAccount() {
    return state.accounts.find((a) => String(a.id) === String(state.selectedAccountId)) || state.accounts[0] || null;
}

function unpaidBills() {
    return (state.unpaidBills || []).filter((b) => !isIncome(b.isPaid) && b.is_paid !== 1 && b.isPaid !== 1);
}

function playSound(name) {
    nui('banking:playSound', { sound: name, soundSet: 'HUD_FRONTEND_DEFAULT_SOUNDSET' });
}

/* ---------- NUI ---------- */

function nui(event, data) {
    return fetch(`https://${RESOURCE}/${event}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(data || {}),
    })
        .then((res) => res.json())
        .catch((err) => {
            console.error(`qb-banking fetch failed (${event})`, err);
            return null;
        });
}

function closeUi(instant) {
    const app = el('app');
    if (!app || app.classList.contains('hidden')) return;
    if (!state.open && !instant) return;

    const finish = (notifyLua) => {
        destroyTilt();
        const dash = document.querySelector('.bk-dash');
        const atm = document.querySelector('.bk-atm');
        if (dash) dash.classList.remove('closing');
        if (atm) atm.classList.remove('closing');
        el('bankStage').classList.remove('closing');
        el('atmStage').classList.remove('closing');
        app.classList.add('hidden');
        closeModal(true);
        if (notifyLua) nui('banking:close', {});
    };

    state.open = false;
    closeModal(true);
    clearTimeout(closeTimer);

    if (instant) {
        finish(false);
        return;
    }

    destroyTilt();
    const dash = document.querySelector('.bk-dash');
    const atm = document.querySelector('.bk-atm');
    const stage = state.surface === 'atm' ? el('atmStage') : el('bankStage');
    if (dash) dash.classList.add('closing');
    if (atm) atm.classList.add('closing');
    if (stage) stage.classList.add('closing');

    closeTimer = setTimeout(() => finish(true), 280);
}

function hydrate(boot) {
    if (!boot) return;
    state.user = boot.user || state.user;
    state.cash = Number(boot.cash || 0);
    state.bank = Number(boot.bank || 0);
    state.accounts = boot.accounts || [];
    state.recentTransactions = boot.recentTransactions || [];
    state.unpaidBills = boot.unpaidBills || [];
    state.weeklySummary = boot.weeklySummary || { totalReceived: 0, totalUsed: 0 };
    state.stats = boot.stats || { totalCount: 0, totalAmount: 0, transactionData: [] };
    state.atmPresets = boot.atmPresets || state.atmPresets;
    const cur = boot.currency || {};
    state.currencySymbol = cur.symbol || '$';
    if (boot.ui) {
        if (boot.ui.bankName && el('brandName')) el('brandName').textContent = boot.ui.bankName;
        if (boot.ui.bankSub && el('brandSub')) el('brandSub').textContent = boot.ui.bankSub;
    }
    if (!state.selectedAccountId && state.accounts[0]) {
        state.selectedAccountId = state.accounts[0].id;
    }
}

function openUi(surface, bootstrap) {
    clearTimeout(closeTimer);
    state.open = true;
    state.surface = surface || 'bank';
    state.section = 'overview';
    state.atmMode = 'withdraw';
    hydrate(bootstrap);
    el('app').classList.remove('hidden');
    const isAtm = state.surface === 'atm';
    el('bankStage').classList.toggle('hidden', isAtm);
    el('bankStage').classList.remove('closing');
    el('atmStage').classList.toggle('hidden', !isAtm);
    el('atmStage').classList.remove('closing');
    portalIntoSurface(el('modalStage'));
    portalIntoSurface(el('toastHost'));
    render();
    startSurfaceTilt();
}

window.addEventListener('message', (event) => {
    const msg = event.data || {};
    const type = msg.type || msg.action;
    const data = msg.data || {};
    if (type === 'banking:open') {
        openUi(data.surface, data.bootstrap);
    } else if (type === 'banking:close') {
        closeUi(true);
    }
});

window.addEventListener('keydown', (event) => {
    if (!state.open) return;
    if (event.key === 'Escape') {
        event.preventDefault();
        if (modal.open) closeModal();
        else closeUi();
    }
});

/* ---------- toast / modal ---------- */

function notify(type, title, message) {
    const host = el('toastHost');
    if (!host) return;
    portalIntoSurface(host);
    host.innerHTML = `
        <div class="toast svelte-197e9cf ${type}">
            ${icon(type === 'success' ? 'circle-check' : type === 'error' ? 'circle-xmark' : 'circle-info', 'ic')}
            <div class="text svelte-197e9cf">
                <div class="title svelte-197e9cf">${escapeHtml(title)}</div>
                ${message ? `<div class="msg svelte-197e9cf">${escapeHtml(message)}</div>` : ''}
            </div>
        </div>
    `;
    clearTimeout(state.toastTimer);
    state.toastTimer = setTimeout(() => { host.innerHTML = ''; }, 2800);
}

function escapeHtml(value) {
    return String(value ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;');
}

function openModal(title, bodyHtml, confirmLabel, onConfirm, tone) {
    modal.open = true;
    modal.onConfirm = onConfirm;
    clearTimeout(modalTimer);
    el('modalTitle').textContent = title;
    el('modalBody').innerHTML = bodyHtml;
    el('modalFoot').innerHTML = `
        <button type="button" class="btn svelte-1fmmn30 ghost" id="modalCancel">Cancel</button>
        <button type="button" class="btn svelte-1fmmn30 ${tone || 'primary'}" id="modalOk">${escapeHtml(confirmLabel)}</button>
    `;
    const stage = el('modalStage');
    portalIntoSurface(stage);
    stage.classList.remove('hidden', 'closing');
    replayAnimation(stage.querySelector('.modal'));
    replayAnimation(stage.querySelector('.overlay'));
    el('modalCancel').onclick = () => closeModal();
    el('modalOk').onclick = () => {
        if (state.busy) return;
        modal.onConfirm && modal.onConfirm();
    };
    const input = el('modalBody').querySelector('input');
    if (input) setTimeout(() => input.focus(), 50);
}

function closeModal(instant) {
    const stage = el('modalStage');
    modal.open = false;
    modal.onConfirm = null;
    clearTimeout(modalTimer);
    if (!stage || stage.classList.contains('hidden')) return;
    if (instant) {
        stage.classList.add('hidden');
        stage.classList.remove('closing');
        return;
    }
    stage.classList.add('closing');
    modalTimer = setTimeout(() => {
        stage.classList.add('hidden');
        stage.classList.remove('closing');
    }, 180);
}

function amountField(maxValue) {
    return `
        <label class="amount svelte-1kny0eu">
            <span class="symbol svelte-1kny0eu">${escapeHtml(state.currencySymbol)}</span>
            <input id="modalAmount" type="text" inputmode="numeric" autocomplete="off" placeholder="Amount" class="svelte-1kny0eu" />
            ${maxValue > 0 ? '<button type="button" class="max-btn svelte-1kny0eu" id="modalMax">MAX</button>' : ''}
        </label>
    `;
}

function readAmount() {
    return parseInt(String(el('modalAmount')?.value || '').replace(/[^0-9]/g, ''), 10) || 0;
}

/* ---------- header / nav ---------- */

function renderHeader() {
    el('topBank').textContent = money(state.bank);
    el('topCash').textContent = money(state.cash);
    el('atmBank').textContent = money(state.bank);
    el('atmCash').textContent = money(state.cash);
    el('userName').textContent = state.user.name || 'Unknown';
    el('userCid').textContent = state.user.citizenid || '---';
    el('userAvatar').textContent = initials(state.user.name);

    const acct = selectedAccount();
    el('acctKind').textContent = acctKind(acct);
    el('acctName').textContent = acct ? acct.holder : 'No account';
    el('acctBal').textContent = money(acct ? acct.balance : 0);
}

function acctKind(acct) {
    if (!acct) return 'Select account';
    if (acct.type === 'personal') return 'Personal';
    if (acct.type === 'shared') return acct.isOwner ? 'Shared · Owner' : 'Shared';
    if (acct.type === 'job') return 'Society';
    return '';
}

function renderNav() {
    const acct = selectedAccount();
    const personal = acct?.type === 'personal';
    const sharedOrJob = acct?.type === 'shared' || acct?.type === 'job';
    const bills = unpaidBills().length;
    const items = NAV.filter((item) => {
        if (item.id === 'bills') return personal;
        if (item.id === 'associates') return sharedOrJob;
        return true;
    });
    el('navList').innerHTML = items.map((item) => `
        <button class="nav-item svelte-19wckgs ${state.section === item.id ? 'active' : ''}" data-nav="${item.id}" type="button">
            <span class="nav-ic svelte-19wckgs">${icon(item.icon, 'ic')}</span>
            <span class="nav-text svelte-19wckgs">
                <span class="nav-title svelte-19wckgs">${item.label}</span>
                <span class="nav-sub svelte-19wckgs">${item.sub}</span>
            </span>
            ${item.id === 'bills' && bills > 0 ? `<span class="badge svelte-19wckgs">${bills}</span>` : ''}
            <span class="indicator svelte-19wckgs"></span>
        </button>
    `).join('');
}

function renderDropdown() {
    const personal = state.accounts.filter((a) => a.type === 'personal');
    const shared = state.accounts.filter((a) => a.type === 'shared');
    const jobs = state.accounts.filter((a) => a.type === 'job');
    const sel = selectedAccount();
    const row = (acct, meta, ic) => `
        <button class="acct svelte-i458n4 ${sel && sel.id === acct.id ? 'active' : ''}" data-acct="${escapeHtml(acct.id)}" type="button">
            <span class="acct-ic ${acct.type} svelte-i458n4">${icon(ic, 'ic')}</span>
            <span class="acct-text svelte-i458n4">
                <span class="acct-name svelte-i458n4">
                    <span class="acct-holder svelte-i458n4">${escapeHtml(acct.holder)}</span>
                    ${acct.isOwner && acct.type === 'shared' ? '<span class="tag svelte-i458n4">Owner</span>' : ''}
                </span>
                <span class="acct-meta svelte-i458n4">${escapeHtml(meta)}</span>
            </span>
            <span class="acct-bal svelte-i458n4">${money(acct.balance)}</span>
        </button>
    `;
    let html = '';
    if (personal.length) {
        html += '<div class="group-label svelte-i458n4">Personal</div>';
        personal.forEach((a) => { html += row(a, 'Personal account', 'building-columns'); });
    }
    if (shared.length) {
        html += '<div class="group-label svelte-i458n4">Shared</div>';
        shared.forEach((a) => {
            const n = (a.users || []).length;
            html += row(a, `${n + 1} member${n === 0 ? '' : 's'}`, 'user-plus');
        });
    }
    if (jobs.length) {
        html += '<div class="group-label svelte-i458n4">Society</div>';
        jobs.forEach((a) => html += row(a, `${String(a.id || '').toUpperCase()} · Society`, 'shield-halved'));
    }
    el('acctDropdown').innerHTML = html;
}

function setSection(id) {
    state.section = id;
    ['Overview', 'Bills', 'History', 'Stats', 'Associates', 'Accounts'].forEach((name) => {
        const node = el('page' + name);
        if (!node) return;
        const show = name.toLowerCase() === id;
        node.classList.toggle('hidden', !show);
        if (show) replayAnimation(node);
    });
    renderNav();
}

/* ---------- pages ---------- */

function emptyState(ic, title, sub) {
    return `
        <div class="empty svelte-okkuw1">
            ${icon(ic, 'ic')}
            <div class="t svelte-okkuw1">${escapeHtml(title)}</div>
            ${sub ? `<div class="s svelte-okkuw1">${escapeHtml(sub)}</div>` : ''}
        </div>
    `;
}

function card(title, body, action) {
    return `
        <section class="card svelte-1d7sg34">
            ${title || action ? `<header class="head svelte-1d7sg34">
                ${title ? `<h3 class="svelte-1d7sg34">${escapeHtml(title)}</h3>` : ''}
                ${action ? `<div class="action svelte-1d7sg34">${action}</div>` : ''}
            </header>` : ''}
            <div class="body svelte-1d7sg34">${body}</div>
        </section>
    `;
}

function actionRow(ic, title, sub, tone, action) {
    return `
        <button type="button" class="row svelte-w9gpdw ${tone || ''}" data-act="${action}">
            <div class="icon-box svelte-w9gpdw">${icon(ic, 'ic')}</div>
            <div class="text svelte-w9gpdw">
                <div class="title svelte-w9gpdw">${escapeHtml(title)}</div>
                ${sub ? `<div class="sub svelte-w9gpdw">${escapeHtml(sub)}</div>` : ''}
            </div>
            ${icon('chevron-right', 'chev svelte-w9gpdw')}
        </button>
    `;
}

function txRow(tx, extraClass) {
    const income = isIncome(tx.isIncome);
    return `
        <div class="tx svelte-${extraClass}">
            <div class="tx-icon svelte-${extraClass} ${income ? 'income' : 'expense'}">${icon(income ? 'arrow-down' : 'arrow-up', 'ic')}</div>
            <div class="tx-text svelte-${extraClass}">
                <div class="tx-desc svelte-${extraClass}">${escapeHtml(tx.description || 'Transaction')}</div>
                <div class="tx-meta svelte-${extraClass}">${escapeHtml(timeAgo(tx.date))} · ${escapeHtml(tx.type || '')}</div>
            </div>
            <div class="tx-amount svelte-${extraClass} ${income ? 'income' : 'expense'}">${signedMoney(tx.amount, income)}</div>
        </div>
    `;
}

function renderOverview() {
    const acct = selectedAccount();
    const personal = acct?.type === 'personal';
    const received = Number(state.weeklySummary.totalReceived || 0);
    const used = Number(state.weeklySummary.totalUsed || 0);
    const net = received - used;
    const bills = unpaidBills();
    const billTotal = bills.reduce((sum, b) => sum + Number(b.amount || 0), 0);
    const recent = (state.recentTransactions || []).slice(0, 8);

    const hero = `
        <div class="hero balance svelte-85n8n7 ${net >= 0 ? 'positive' : 'negative'}">
            <div class="hero-bg svelte-85n8n7"></div>
            <div class="hero-content svelte-85n8n7">
                <div class="hero-head svelte-85n8n7">
                    ${icon('chart-line', 'hero-ic')}
                    <div class="hero-label svelte-85n8n7">${escapeHtml(personal ? 'Personal Account' : (acct?.holder || 'Account'))}</div>
                </div>
                <div class="hero-amount svelte-85n8n7 ${net >= 0 ? 'up' : 'down'}">${signedMoney(net, net >= 0)}</div>
                <div class="hero-sub svelte-85n8n7">Net change over the last 7 days</div>
                <div class="hero-meta svelte-85n8n7">
                    <span class="chip income svelte-85n8n7">${icon('arrow-down', 'ic')} Income ${money(received)}</span>
                    <span class="chip expense svelte-85n8n7">${icon('arrow-up', 'ic')} Expenses ${money(used)}</span>
                    ${bills.length ? `<span class="chip bills svelte-85n8n7">${icon('receipt', 'ic')} ${bills.length}</span>` : ''}
                </div>
            </div>
            <button class="refresh svelte-85n8n7" type="button" data-act="refresh" aria-label="Refresh">${icon('rotate')}</button>
        </div>
    `;

    let actions = '';
    if (personal) {
        actions += actionRow('right-left', 'Transfer money', 'Send funds to another player by server ID', 'primary', 'transfer');
        actions += actionRow('receipt', 'Pay all bills', bills.length ? `${bills.length} pending · ${money(billTotal)}` : 'No outstanding invoices', bills.length ? 'danger' : '', 'payAll');
        actions += actionRow('arrow-down', 'Deposit cash', 'Move cash into your bank', 'success', 'depositCash');
        actions += actionRow('arrow-up', 'Withdraw cash', 'Move bank funds to your wallet', '', 'withdrawCash');
    } else {
        actions += actionRow('arrow-down', 'Deposit to account', 'Move funds from your bank into this account', 'success', 'depositAcct');
        actions += actionRow('arrow-up', 'Withdraw from account', 'Move funds from this account to your bank', 'primary', 'withdrawAcct');
        actions += actionRow('right-left', 'Transfer money', 'Send funds from your personal bank to another player', '', 'transfer');
    }

    const txs = recent.length
        ? recent.map((t) => txRow(t, '85n8n7')).join('')
        : emptyState('clock', 'No recent activity', 'Your transactions will show up here');

    el('pageOverview').innerHTML = `
        <div class="dash svelte-85n8n7">
            ${hero}
            <div class="grid svelte-85n8n7">
                <div class="col-left svelte-85n8n7">${card('Quick actions', actions)}</div>
                <div class="col-right svelte-85n8n7">${card('Latest Transactions', txs)}</div>
            </div>
        </div>
    `;
}

function renderBills() {
    const bills = unpaidBills();
    const total = bills.reduce((sum, b) => sum + Number(b.amount || 0), 0);
    if (!bills.length) {
        el('pageBills').innerHTML = `<div class="dash svelte-dokzcm">${card('Outstanding Invoices', emptyState('receipt', 'All clear', 'No unpaid invoices'))}</div>`;
        return;
    }
    const rows = bills.map((b) => `
        <div class="bill svelte-dokzcm">
            <div class="bill-icon svelte-dokzcm">${icon('receipt')}</div>
            <div class="bill-text svelte-dokzcm">
                <div class="bill-desc svelte-dokzcm">${escapeHtml(b.description || 'Bill')}</div>
                <div class="bill-meta svelte-dokzcm">${escapeHtml(b.type || 'bill')} · ${escapeHtml(timeAgo(b.date || b.created_at))}</div>
            </div>
            <div class="bill-amount svelte-dokzcm">${money(b.amount)}</div>
            <button class="pay svelte-dokzcm" type="button" data-pay="${escapeHtml(b.id)}">Pay</button>
        </div>
    `).join('');
    el('pageBills').innerHTML = `
        <div class="dash svelte-dokzcm">
            ${card('Outstanding Invoices', `
                <div class="summary svelte-dokzcm">
                    <div><div class="lbl svelte-dokzcm">Outstanding</div><div class="amt svelte-dokzcm">${money(total)}</div></div>
                    <div class="count svelte-dokzcm">${bills.length} invoice${bills.length === 1 ? '' : 's'}</div>
                </div>
            `, `<button type="button" class="btn svelte-1fmmn30 primary" data-act="payAll">${icon('check', 'ic')} <span>Pay all</span></button>`)}
            ${card('Bills', rows)}
        </div>
    `;
}

function renderHistory() {
    const list = state.recentTransactions || [];
    el('pageHistory').innerHTML = `
        <div class="dash svelte-1gm7ntc">
            ${card('History', `
                <div class="filters svelte-1gm7ntc">
                    <label class="search svelte-1gm7ntc">
                        ${icon('magnifying-glass', 'ic')}
                        <input type="text" id="histSearch" placeholder="Search transactions" class="svelte-1gm7ntc" />
                    </label>
                    <div class="chips svelte-1gm7ntc">
                        <button type="button" class="chip svelte-1gm7ntc ${state.histFilter === 'all' ? 'active' : ''}" data-filter="all">All</button>
                        <button type="button" class="chip svelte-1gm7ntc ${state.histFilter === 'income' ? 'active' : ''}" data-filter="income">Income</button>
                        <button type="button" class="chip svelte-1gm7ntc ${state.histFilter === 'expense' ? 'active' : ''}" data-filter="expense">Expense</button>
                    </div>
                </div>
                <div class="list svelte-1gm7ntc" id="histList">${list.map((t) => txRow(t, '1gm7ntc')).join('') || emptyState('clock', 'No transactions', '')}</div>
            `, `<button class="trash svelte-1gm7ntc" type="button" data-act="clearHistory" aria-label="Clear">${icon('trash')}</button>`)}
        </div>
    `;
}

function renderStats() {
    const s = state.stats || {};
    const days = buildDailyTotals(s.transactionData || []);
    const peak = Math.max(1, ...days.flatMap((d) => [d.income, d.expense]));
    const incomeTotal = days.reduce((sum, d) => sum + d.income, 0);
    const expenseTotal = days.reduce((sum, d) => sum + d.expense, 0);
    const net = incomeTotal - expenseTotal;
    const hasData = incomeTotal > 0 || expenseTotal > 0;

    const tile = (ic, extra, label, value, valueClass) => `
        <div class="kpi svelte-zc4bdd">
            <div class="kpi-icon ${extra} svelte-zc4bdd">${icon(ic, 'ic')}</div>
            <div class="kpi-text svelte-zc4bdd">
                <div class="kpi-label svelte-zc4bdd">${escapeHtml(label)}</div>
                <div class="kpi-value ${valueClass || ''} svelte-zc4bdd">${value}</div>
            </div>
        </div>
    `;

    el('pageStats').innerHTML = `
        <div class="dash svelte-zc4bdd">
            <div class="kpi-grid svelte-zc4bdd">
                ${tile('receipt', '', 'Transactions', String(s.totalCount || 0))}
                ${tile('coins', 'money', 'Total Volume', money(s.totalAmount || 0))}
                ${tile('arrow-down', 'income', 'Recent Income', money(incomeTotal || state.weeklySummary.totalReceived), 'income-text')}
                ${tile('arrow-up', 'expense', 'Recent Expenses', money(expenseTotal || state.weeklySummary.totalUsed), 'expense-text')}
            </div>
            <div class="chart-card svelte-zc4bdd">
                <div class="chart-head svelte-zc4bdd">
                    <div>
                        <h3 class="svelte-zc4bdd">Activity Trend</h3>
                        <span class="chart-sub svelte-zc4bdd">Daily totals · last 14 days</span>
                    </div>
                    <div class="legend svelte-zc4bdd">
                        <span class="legend-item svelte-zc4bdd"><span class="swatch income svelte-zc4bdd"></span> Income</span>
                        <span class="legend-item svelte-zc4bdd"><span class="swatch expense svelte-zc4bdd"></span> Expense</span>
                    </div>
                </div>
                ${hasData ? renderTrendChart(days, peak, incomeTotal > 0, expenseTotal > 0) : emptyState('chart-line', 'No data yet', 'Use your account to populate stats')}
            </div>
            <div class="net-card svelte-zc4bdd">
                <div class="net-row svelte-zc4bdd">
                    <div class="net-cell svelte-zc4bdd">
                        <div class="net-label svelte-zc4bdd">Income</div>
                        <div class="net-amt income svelte-zc4bdd">${money(incomeTotal)}</div>
                    </div>
                    <div class="net-cell svelte-zc4bdd">
                        <div class="net-label svelte-zc4bdd">Expenses</div>
                        <div class="net-amt expense svelte-zc4bdd">${money(expenseTotal)}</div>
                    </div>
                    <div class="net-cell highlight svelte-zc4bdd">
                        <div class="net-label svelte-zc4bdd">Net Position</div>
                        <div class="net-amt ${net >= 0 ? 'income' : 'expense'} svelte-zc4bdd">${signedMoney(net, net >= 0)}</div>
                    </div>
                </div>
            </div>
        </div>
    `;
}

function startOfDay(value) {
    const date = new Date(value);
    date.setHours(0, 0, 0, 0);
    return date.getTime();
}

function parseDate(value) {
    if (value instanceof Date) return value;
    if (typeof value === 'number') return new Date(value);
    return new Date(String(value ?? '').replace(' ', 'T'));
}

function buildDailyTotals(rows) {
    const today = startOfDay(new Date());
    const days = [];
    for (let i = 13; i >= 0; i--) days.push({ day: today - i * 86400000, income: 0, expense: 0 });
    (rows || []).forEach((tx) => {
        const date = parseDate(tx.date);
        if (isNaN(date.getTime())) return;
        const idx = days.findIndex((d) => d.day === startOfDay(date));
        if (idx === -1) return;
        const amount = Math.abs(Number(tx.amount) || 0);
        if (isIncome(tx.isIncome)) days[idx].income += amount;
        else days[idx].expense += amount;
    });
    return days;
}

function chartPoints(days, key, peak) {
    const width = 1000;
    const height = 240;
    const padX = 14;
    const padTop = 18;
    const padBottom = 28;
    const innerW = width - padX * 2;
    const innerH = height - padTop - padBottom;
    if (!days.length) return [];
    return days.map((day, index) => {
        const x = days.length === 1 ? padX + innerW / 2 : padX + index / (days.length - 1) * innerW;
        const y = padTop + innerH - (day[key] / peak) * innerH;
        return { x, y };
    });
}

function curvePath(points) {
    if (!points.length) return '';
    if (points.length === 1) return `M ${points[0].x} ${points[0].y}`;
    let d = `M ${points[0].x} ${points[0].y}`;
    for (let i = 0; i < points.length - 1; i++) {
        const a = points[i];
        const b = points[i + 1];
        const mid = (a.x + b.x) / 2;
        d += ` C ${mid} ${a.y}, ${mid} ${b.y}, ${b.x} ${b.y}`;
    }
    return d;
}

function areaPath(points) {
    if (!points.length) return '';
    const baseY = 18 + (240 - 18 - 28);
    const line = curvePath(points);
    const last = points[points.length - 1];
    const first = points[0];
    return `${line} L ${last.x} ${baseY} L ${first.x} ${baseY} Z`;
}

function axisMoney(value) {
    const n = Math.round(Number(value) || 0);
    if (n >= 1000000) return state.currencySymbol + (n / 1000000).toFixed(1).replace(/\.0$/, '') + 'm';
    if (n >= 1000) return state.currencySymbol + (n / 1000).toFixed(1).replace(/\.0$/, '') + 'k';
    return money(n);
}

function renderTrendChart(days, peak, showIncome, showExpense) {
    const incomePts = chartPoints(days, 'income', peak);
    const expensePts = chartPoints(days, 'expense', peak);
    const incomeLine = curvePath(incomePts);
    const expenseLine = curvePath(expensePts);
    const incomeArea = areaPath(incomePts);
    const expenseArea = areaPath(expensePts);
    const padX = 14;
    const padTop = 18;
    const innerH = 240 - 18 - 28;
    const step = Math.max(1, Math.floor(days.length / 7));
    const labels = days.map((day, index) => {
        if (index % step !== 0) return '';
        const x = days.length === 1 ? 14 + (1000 - 28) / 2 : 14 + index / (days.length - 1) * (1000 - 28);
        const pct = (x / 1000) * 100;
        return `<span class="svelte-zc4bdd" style="left:${pct}%">${escapeHtml(new Date(day.day).toLocaleDateString('en-US', { month: 'short', day: 'numeric' }))}</span>`;
    }).join('');

    const incomeDots = incomePts.map((p) => `<circle r="2.5" fill="#84cc16" vector-effect="non-scaling-stroke" cx="${p.x}" cy="${p.y}"></circle>`).join('');
    const expenseDots = expensePts.map((p) => `<circle r="2.5" fill="#ff3b3b" vector-effect="non-scaling-stroke" cx="${p.x}" cy="${p.y}"></circle>`).join('');

    return `
        <div class="chart-frame svelte-zc4bdd">
            <div class="y-axis svelte-zc4bdd">
                <span>${escapeHtml(axisMoney(peak))}</span>
                <span>${escapeHtml(axisMoney(peak / 2))}</span>
                <span>${escapeHtml(axisMoney(0))}</span>
            </div>
            <svg class="chart-svg svelte-zc4bdd" preserveAspectRatio="none" role="img" viewBox="0 0 1000 240" aria-label="Daily income vs expense over the last 14 days">
                <defs>
                    <linearGradient id="income-grad" x1="0" y1="0" x2="0" y2="1">
                        <stop offset="0%" stop-color="#84cc16" stop-opacity="0.32"></stop>
                        <stop offset="100%" stop-color="#84cc16" stop-opacity="0"></stop>
                    </linearGradient>
                    <linearGradient id="expense-grad" x1="0" y1="0" x2="0" y2="1">
                        <stop offset="0%" stop-color="#ff3b3b" stop-opacity="0.30"></stop>
                        <stop offset="100%" stop-color="#ff3b3b" stop-opacity="0"></stop>
                    </linearGradient>
                </defs>
                <line class="grid svelte-zc4bdd" vector-effect="non-scaling-stroke" x1="${padX}" y1="${padTop}" x2="${1000 - padX}" y2="${padTop}"></line>
                <line class="grid svelte-zc4bdd" vector-effect="non-scaling-stroke" x1="${padX}" y1="${padTop + innerH / 2}" x2="${1000 - padX}" y2="${padTop + innerH / 2}"></line>
                <line class="grid baseline svelte-zc4bdd" vector-effect="non-scaling-stroke" x1="${padX}" y1="${padTop + innerH}" x2="${1000 - padX}" y2="${padTop + innerH}"></line>
                ${showExpense ? expenseTotalPath(expenseArea, expenseLine) : ''}
                ${showIncome ? incomeTotalPath(incomeArea, incomeLine) : ''}
                ${showIncome ? incomeDots : ''}
                ${showExpense ? expenseDots : ''}
            </svg>
            <div class="x-axis svelte-zc4bdd">${labels}</div>
        </div>
    `;
}

function expenseTotalPath(area, line) {
    if (!area) return '';
    return `<path fill="url(#expense-grad)" d="${area}"></path><path class="line expense svelte-zc4bdd" fill="none" stroke="#ff3b3b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke" d="${line}"></path>`;
}

function incomeTotalPath(area, line) {
    if (!area) return '';
    return `<path fill="url(#income-grad)" d="${area}"></path><path class="line income svelte-zc4bdd" fill="none" stroke="#84cc16" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke" d="${line}"></path>`;
}

function renderAssociates() {
    const acct = selectedAccount();
    if (!acct || acct.type === 'personal') {
        el('pageAssociates').innerHTML = `<div class="dash svelte-1m6g3nn">${card('Associates', emptyState('user-plus', 'Select a shared or society account', ''))}</div>`;
        return;
    }
    if (acct.type === 'job') {
        el('pageAssociates').innerHTML = `<div class="dash svelte-1m6g3nn">${card('Associates', `
            <div class="info svelte-1m6g3nn">
                <div class="info-icon svelte-1m6g3nn">${icon('briefcase')}</div>
                <div class="info-text">
                    <div class="info-title svelte-1m6g3nn">Job account</div>
                    <div class="info-sub svelte-1m6g3nn">Anyone with the <strong class="svelte-1m6g3nn">${escapeHtml(String(acct.id || '').toUpperCase())}</strong> job can deposit and withdraw.</div>
                </div>
            </div>
        `)}</div>`;
        return;
    }
    const users = acct.users || [];
    const rows = users.map((u) => `
        <div class="row svelte-1m6g3nn">
            <div class="avatar svelte-1m6g3nn">${escapeHtml(initials(u.name))}</div>
            <div class="row-text svelte-1m6g3nn">
                <div class="row-name svelte-1m6g3nn">${escapeHtml(u.name || 'Member')}</div>
                <div class="row-id svelte-1m6g3nn">${escapeHtml(u.identifier || '')}</div>
            </div>
            ${acct.isOwner ? `<button class="kick svelte-1m6g3nn" type="button" data-kick="${escapeHtml(u.identifier)}" title="Remove">${icon('user-minus')}</button>` : ''}
        </div>
    `).join('') || emptyState('user-plus', 'No members yet', 'Invite by server ID');

    el('pageAssociates').innerHTML = `<div class="dash svelte-1m6g3nn">${card('Associates', `
        <div class="row owner svelte-1m6g3nn">
            <div class="avatar accent svelte-1m6g3nn">${escapeHtml(initials(acct.holder))}</div>
            <div class="row-text svelte-1m6g3nn">
                <div class="row-name svelte-1m6g3nn">${escapeHtml(acct.holder)} ${acct.owner === state.user.citizenid ? '<span class="tag you svelte-1m6g3nn">You</span>' : ''}</div>
                <div class="row-id svelte-1m6g3nn">${escapeHtml(acct.owner || '')}</div>
            </div>
            <span class="tag owner-tag svelte-1m6g3nn">Owner</span>
        </div>
        ${rows}
    `, acct.isOwner ? `<button class="invite svelte-1m6g3nn" type="button" data-act="invite">${icon('user-plus')} Invite</button>` : '')}</div>`;
}

function renderAccounts() {
    const personal = state.accounts.find((a) => a.type === 'personal');
    const shared = state.accounts.filter((a) => a.type === 'shared');
    const jobs = state.accounts.filter((a) => a.type === 'job');
    const hero = personal ? `
        <div class="acc-card hero svelte-1u20cu4">
            <div class="card-row svelte-1u20cu4">
                <div class="card-text">
                    <div class="holder svelte-1u20cu4">${escapeHtml(personal.holder)}</div>
                    <div class="num svelte-1u20cu4">${escapeHtml(personal.cardNumber || personal.card_number || '')}</div>
                </div>
            </div>
            <div class="balance svelte-1u20cu4">
                <span class="lbl svelte-1u20cu4">Available</span>
                <span class="amt svelte-1u20cu4">${money(personal.balance)}</span>
            </div>
        </div>
    ` : '';

    const sharedRows = shared.map((a) => `
        <div class="acc-row svelte-1u20cu4">
            <div class="acc-info svelte-1u20cu4">
                <div class="acc-head svelte-1u20cu4">
                    <span class="acc-name svelte-1u20cu4">${escapeHtml(a.holder)}</span>
                    ${a.isOwner ? '<span class="tag owner svelte-1u20cu4">Owner</span>' : ''}
                    ${a.frozen ? `<span class="tag frozen svelte-1u20cu4">${icon('snowflake')} Frozen</span>` : ''}
                </div>
            </div>
            <div class="acc-bal svelte-1u20cu4">${money(a.balance)}</div>
            ${a.isOwner ? `
                <button class="ab svelte-1u20cu4" type="button" data-rename="${escapeHtml(a.id)}" title="Rename">${icon('pen')}</button>
                <button class="ab danger svelte-1u20cu4" type="button" data-delete="${escapeHtml(a.id)}" title="Close">${icon('trash')}</button>
            ` : ''}
        </div>
    `).join('');

    const jobRows = jobs.map((a) => `
        <div class="acc-row svelte-1u20cu4">
            <div class="acc-info svelte-1u20cu4">
                <div class="acc-head svelte-1u20cu4"><span class="acc-name svelte-1u20cu4">${escapeHtml(a.holder)}</span></div>
            </div>
            <div class="acc-bal svelte-1u20cu4">${money(a.balance)}</div>
        </div>
    `).join('');

    el('pageAccounts').innerHTML = `
        <div class="dash svelte-1u20cu4">
            ${card('Personal', hero)}
            ${card('Shared accounts', sharedRows || emptyState('credit-card', 'No shared accounts', 'Create one to split funds'), `<button class="add svelte-1u20cu4" type="button" data-act="createShared">${icon('plus')} NEW</button>`)}
            ${jobs.length ? card('Society', jobRows) : ''}
        </div>
    `;
}

function renderAtm() {
    const amounts = (state.atmPresets && state.atmPresets.amounts) || [100, 500, 1000, 2000, 5000, 10000];
    el('atmBody').innerHTML = `
        <div class="atm-head svelte-124kszw">
            <div class="atm-icon svelte-124kszw">${icon('building-columns')}</div>
            <div class="atm-text">
                <div class="atm-title svelte-124kszw">Self-service Terminal</div>
                <div class="atm-sub svelte-124kszw">Withdraw or deposit cash</div>
            </div>
        </div>
        <div class="mode-toggle svelte-124kszw">
            <button type="button" class="m svelte-124kszw ${state.atmMode === 'withdraw' ? 'active' : ''}" data-mode="withdraw">${icon('arrow-up')} Withdraw</button>
            <button type="button" class="m svelte-124kszw ${state.atmMode === 'deposit' ? 'active' : ''}" data-mode="deposit">${icon('arrow-down')} Deposit</button>
        </div>
        <div class="presets svelte-124kszw">
            ${amounts.map((n) => `<button class="preset svelte-124kszw" type="button" data-preset="${n}">${money(n)}</button>`).join('')}
        </div>
        <div class="entry svelte-124kszw">
            ${amountField(state.atmMode === 'withdraw' ? state.bank : state.cash)}
            <button type="button" class="btn svelte-1fmmn30 ${state.atmMode === 'withdraw' ? 'primary' : 'success'} full" id="atmGo">
                ${icon(state.atmMode === 'withdraw' ? 'arrow-up' : 'arrow-down', 'ic')}
                <span>${state.atmMode === 'withdraw' ? 'Withdraw' : 'Deposit'}</span>
            </button>
        </div>
    `;
    const maxBtn = el('modalMax');
    if (maxBtn) maxBtn.id = 'atmMax';
    const amt = el('modalAmount');
    if (amt) amt.id = 'atmAmount';
}

function render() {
    renderHeader();
    renderNav();
    renderDropdown();
    if (state.surface === 'atm') {
        renderAtm();
        return;
    }
    renderOverview();
    renderBills();
    renderHistory();
    renderStats();
    renderAssociates();
    renderAccounts();
    setSection(state.section);
}

async function refreshBoot() {
    const boot = await nui('banking:getBootstrap', {});
    if (boot) hydrate(boot);
    render();
}

/* ---------- actions ---------- */

async function doTransfer() {
    openModal('Transfer Money', `
        <label class="field svelte-85n8n7"><span class="svelte-85n8n7">Recipient ID</span>
            <input id="xferId" type="text" inputmode="numeric" placeholder="Server ID" class="svelte-85n8n7" /></label>
        <label class="field svelte-85n8n7"><span class="svelte-85n8n7">Amount</span>${amountField(state.bank)}</label>
        <label class="field svelte-85n8n7"><span class="svelte-85n8n7">Comment (optional)</span>
            <input id="xferNote" type="text" placeholder="What is this for?" maxlength="64" class="svelte-85n8n7" /></label>
    `, 'Send', async () => {
        const id = parseInt(el('xferId').value, 10);
        const amount = readAmount();
        if (!id || !amount) return notify('error', 'Invalid input', 'Provide amount and ID');
        state.busy = true;
        const res = await nui('banking:transferMoney', { id, amount, comment: el('xferNote').value });
        state.busy = false;
        if (res && res.success) {
            closeModal();
            notify('success', 'Transfer sent', res.message || '');
            await refreshBoot();
        } else notify('error', 'Transfer failed', (res && res.message) || '');
    });
}

function promptAmount(title, maxValue, label, tone, send) {
    openModal(title, `<p class="hint svelte-85n8n7">${label}</p>${amountField(maxValue)}`, title, async () => {
        const amount = readAmount();
        if (!amount) return notify('error', 'Invalid amount', '');
        state.busy = true;
        const res = await send(amount);
        state.busy = false;
        if (res && (res.success || res === true)) {
            closeModal();
            notify('success', title, money(amount));
            await refreshBoot();
        } else notify('error', title + ' failed', (res && res.message) || '');
    }, tone);
}

async function handleAction(act) {
    const acct = selectedAccount();
    playSound('SELECT');
    if (act === 'refresh') return refreshBoot();
    if (act === 'transfer') return doTransfer();
    if (act === 'depositCash') {
        return promptAmount('Deposit', state.cash, `Cash on hand: <strong>${money(state.cash)}</strong>`, 'success', (amount) => nui('banking:atmDeposit', { amount }));
    }
    if (act === 'withdrawCash') {
        return promptAmount('Withdraw', state.bank, `From your bank: <strong>${money(state.bank)}</strong>`, 'primary', (amount) => nui('banking:atmWithdraw', { amount }));
    }
    if (act === 'depositAcct' && acct) {
        return promptAmount('Deposit to account', state.bank, `Bank balance: <strong>${money(state.bank)}</strong>`, 'success', (amount) => nui('banking:depositToAccount', { accountId: acct.id, amount }));
    }
    if (act === 'withdrawAcct' && acct) {
        return promptAmount('Withdraw from account', Number(acct.balance), `Account balance: <strong>${money(acct.balance)}</strong>`, 'primary', (amount) => nui('banking:withdrawFromAccount', { accountId: acct.id, amount }));
    }
    if (act === 'payAll') {
        state.busy = true;
        const res = await nui('banking:payAllBills', {});
        state.busy = false;
        if (res && (res.success === true || res === true)) notify('success', 'All bills paid', '');
        else notify('error', 'Payment failed', (res && res.message) || '');
        return refreshBoot();
    }
    if (act === 'clearHistory') {
        openModal('Clear history', '<p class="warn svelte-1gm7ntc">This cannot be undone. All your transaction records will be deleted.</p>', 'Clear', async () => {
            await nui('banking:deleteHistory', {});
            closeModal();
            await refreshBoot();
        }, 'danger');
        return;
    }
    if (act === 'invite' && acct) {
        openModal('Invite member', `<label class="field svelte-85n8n7"><span class="svelte-85n8n7">Server ID</span>
            <input id="inviteId" type="text" inputmode="numeric" placeholder="Player ID" class="svelte-85n8n7" /></label>`, 'Invite', async () => {
            const userId = parseInt(el('inviteId').value, 10);
            if (!userId) return notify('error', 'Invalid ID', 'Server ID must be a number');
            const res = await nui('banking:addUserToAccount', { accountId: acct.id, userId });
            if (res && res.success) {
                closeModal();
                notify('success', 'Member added', res.userName || '');
                await refreshBoot();
            } else notify('error', 'Invite failed', (res && res.message) || '');
        });
        return;
    }
    if (act === 'createShared') {
        openModal('New shared account', `
            <label class="field svelte-85n8n7"><span class="svelte-85n8n7">Account name</span>
                <input id="newName" type="text" placeholder="Account name" class="svelte-85n8n7" /></label>
            <label class="field svelte-85n8n7"><span class="svelte-85n8n7">Initial deposit</span>${amountField(state.bank)}</label>
        `, 'Create', async () => {
            const holder = el('newName').value.trim();
            const initialDeposit = readAmount();
            const res = await nui('banking:createSharedAccount', { holder, initialDeposit });
            if (res && res.success) {
                closeModal();
                notify('success', 'Account created', '');
                await refreshBoot();
            } else notify('error', 'Failed', (res && res.message) || '');
        });
    }
}

async function runAtm(amount) {
    if (!amount) return notify('error', 'Invalid amount', '');
    const event = state.atmMode === 'withdraw' ? 'banking:atmWithdraw' : 'banking:atmDeposit';
    const res = await nui(event, { amount });
    if (res && res.success) {
        notify('success', state.atmMode === 'withdraw' ? 'Withdrawn' : 'Deposited', money(amount));
        await refreshBoot();
    } else notify('error', 'ATM failed', (res && res.message) || 'Insufficient funds');
}

/* ---------- clicks ---------- */

document.addEventListener('click', async (event) => {
    const t = event.target.closest('[data-nav],[data-acct],[data-act],[data-pay],[data-kick],[data-rename],[data-delete],[data-mode],[data-preset],[data-filter],#closeBank,#closeAtm,#acctTrigger,#modalClose,#modalOverlay,#modalMax,#atmGo,#atmMax');
    if (!t) {
        if (!event.target.closest('#acctSwitcher')) {
            const drop = el('acctDropdown');
            if (drop) drop.classList.add('hidden');
        }
        return;
    }
    if (t.id === 'closeBank' || t.id === 'closeAtm') return closeUi();
    if (t.id === 'modalClose' || t.id === 'modalOverlay') return closeModal();
    if (t.id === 'acctTrigger') {
        playSound('SELECT');
        el('acctDropdown').classList.toggle('hidden');
        el('acctSwitcher').classList.toggle('open');
        return;
    }
    if (t.dataset.nav) {
        playSound('NAV_UP_DOWN');
        el('acctDropdown').classList.add('hidden');
        setSection(t.dataset.nav);
        return;
    }
    if (t.dataset.acct) {
        playSound('NAV_UP_DOWN');
        state.selectedAccountId = t.dataset.acct;
        el('acctDropdown').classList.add('hidden');
        const hist = await nui('banking:getHistory', { accountId: t.dataset.acct });
        const week = await nui('banking:getWeeklySummary', { accountId: t.dataset.acct });
        const stats = await nui('banking:getStats', { accountId: t.dataset.acct });
        if (hist) state.recentTransactions = hist;
        if (week) state.weeklySummary = week;
        if (stats) state.stats = stats;
        const acct = selectedAccount();
        if (acct && acct.type !== 'personal' && state.section === 'bills') state.section = 'overview';
        if (acct && acct.type === 'personal' && state.section === 'associates') state.section = 'overview';
        render();
        return;
    }
    if (t.dataset.act) return handleAction(t.dataset.act);
    if (t.dataset.pay) {
        const res = await nui('banking:payBill', { id: t.dataset.pay });
        if (res && (res.success === true || res === true)) notify('success', 'Bill paid', '');
        else notify('error', 'Payment failed', (res && res.message) || '');
        return refreshBoot();
    }
    if (t.dataset.kick) {
        const acct = selectedAccount();
        await nui('banking:removeUserFromAccount', { accountId: acct.id, user: t.dataset.kick });
        notify('success', 'Member removed', '');
        return refreshBoot();
    }
    if (t.dataset.rename) {
        openModal('Rename account', `<label class="field svelte-85n8n7"><span class="svelte-85n8n7">New name</span>
            <input id="renName" type="text" class="svelte-85n8n7" /></label>`, 'Save', async () => {
            const newName = el('renName').value.trim();
            await nui('banking:renameAccount', { id: t.dataset.rename, newName });
            closeModal();
            await refreshBoot();
        });
        return;
    }
    if (t.dataset.delete) {
        openModal('Close account?', '<p class="warn svelte-1gm7ntc">The remaining balance returns to your bank.</p>', 'Close account', async () => {
            await nui('banking:deleteAccount', { accountId: t.dataset.delete });
            closeModal();
            state.selectedAccountId = null;
            await refreshBoot();
        }, 'danger');
        return;
    }
    if (t.dataset.mode) {
        state.atmMode = t.dataset.mode;
        renderAtm();
        return;
    }
    if (t.dataset.preset) return runAtm(parseInt(t.dataset.preset, 10));
    if (t.id === 'atmGo') {
        const box = el('atmAmount');
        return runAtm(parseInt(String(box && box.value || '').replace(/[^0-9]/g, ''), 10) || 0);
    }
    if (t.id === 'atmMax' || t.id === 'modalMax') {
        const input = el('atmAmount') || el('modalAmount');
        const max = state.surface === 'atm'
            ? (state.atmMode === 'withdraw' ? state.bank : state.cash)
            : 0;
        if (input) input.value = String(Math.floor(max));
        return;
    }
    if (t.dataset.filter) {
        state.histFilter = t.dataset.filter;
        document.querySelectorAll('.chips .chip').forEach((chip) => {
            chip.classList.toggle('active', chip.dataset.filter === state.histFilter);
        });
        const list = el('histList');
        if (!list) return;
        const rows = visibleHistory();
        list.innerHTML = rows.map((tx) => txRow(tx, '1gm7ntc')).join('') || emptyState('clock', 'No transactions', '');
    }
});

function visibleHistory() {
    const q = String(el('histSearch')?.value || '').toLowerCase();
    return (state.recentTransactions || []).filter((tx) => {
        if (state.histFilter === 'income' && !isIncome(tx.isIncome)) return false;
        if (state.histFilter === 'expense' && isIncome(tx.isIncome)) return false;
        if (q && !String(tx.description || '').toLowerCase().includes(q)) return false;
        return true;
    });
}

document.addEventListener('input', (event) => {
    if (event.target.id === 'histSearch') {
        const list = el('histList');
        if (!list) return;
        const rows = visibleHistory();
        list.innerHTML = rows.map((tx) => txRow(tx, '1gm7ntc')).join('') || emptyState('clock', 'No transactions', '');
    }
    if (event.target.id === 'modalAmount' || event.target.id === 'atmAmount') {
        event.target.value = event.target.value.replace(/[^0-9]/g, '');
    }
});

nuiReadyPing();
setTimeout(nuiReadyPing, 400);
setTimeout(nuiReadyPing, 1200);
