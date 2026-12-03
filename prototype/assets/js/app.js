// Hi, Swifties Web 版前端逻辑：本地账号、帖子、评论、收藏均存于浏览器 localStorage。
(function () {
  'use strict';
  const DATA = window.SWIFTIES_DATA;
  const app = document.getElementById('app');

  const STORAGE = {
    accounts: 'auth_accounts',
    loggedIn: 'auth_logged_in_email',
    posts: 'user_posts',
    comments: 'comments',
    favorites: 'favorites'
  };

  function readJSON(key, fallback) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(decodeURIComponent(raw)) : fallback;
    } catch (e) { return fallback; }
  }
  function saveJSON(key, value) {
    localStorage.setItem(key, encodeURIComponent(JSON.stringify(value)));
  }

  const seedPostIds = new Set(DATA.seedPosts.map(p => p.id));
  const savedUserPosts = readJSON(STORAGE.posts, []);
  const savedComments = readJSON(STORAGE.comments, []);
  const seedOnlyMissing = DATA.seedComments.filter(c => !savedComments.some(s => s.id === c.id));

  const state = {
    accounts: readJSON(STORAGE.accounts, []),
    loggedInEmail: localStorage.getItem(STORAGE.loggedIn),
    posts: DATA.seedPosts.concat(savedUserPosts),
    comments: savedComments.concat(seedOnlyMissing),
    favorites: readJSON(STORAGE.favorites, [])
  };

  let communityTag = '全部';
  let newsCategory = '全部';

  function currentAccount() {
    if (!state.loggedInEmail) return null;
    return state.accounts.find(a => a.email === state.loggedInEmail) || null;
  }
  function saveAccounts() { saveJSON(STORAGE.accounts, state.accounts); }
  function savePosts() {
    const userPosts = state.posts.filter(p => !seedPostIds.has(p.id));
    saveJSON(STORAGE.posts, userPosts);
  }
  function saveComments() { saveJSON(STORAGE.comments, state.comments); }
  function saveFavorites() { saveJSON(STORAGE.favorites, state.favorites); }

  function esc(value) {
    return String(value ?? '').replace(/[&<>"']/g, ch => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[ch]));
  }

  function navigate(path) {
    location.hash = path.startsWith('#') ? path : '#/' + path.replace(/^\//, '');
  }

  function routeParts() {
    const hash = location.hash.replace(/^#/, '');
    return hash.split('/').filter(Boolean);
  }

  function typeLabel(type) { return type === 'tv' ? "重录版 Taylor's Version" : '原版专辑'; }
  function albumById(id) { return DATA.albums.find(a => a.id === id); }
  function postById(id) { return state.posts.find(p => p.id === id); }
  function commentsFor(postId) { return state.comments.filter(c => c.postId === postId); }

  function renderNav(active) {
    const items = [
      { key: 'home', label: '首页', icon: '♪', path: '/home' },
      { key: 'community', label: '社区', icon: '💬', path: '/community' },
      { key: 'news', label: '资讯', icon: '📰', path: '/news' },
      { key: 'profile', label: '我的', icon: '👤', path: '/profile' }
    ];
    return `<nav class="nav">${items.map(item =>
      `<button class="${active === item.key ? 'active' : ''}" data-nav="${item.path}">
        <span class="icon">${item.icon}</span><span>${item.label}</span>
      </button>`).join('')}</nav>`;
  }

  function renderHome() {
    const albums = [...DATA.albums].sort((a, b) => a.year - b.year);
    const list = albums.map(album => `
      <div class="card row">
        <button class="album-row" data-album="${album.id}">
          <span class="cover">♪</span>
          <span class="album-meta">
            <span class="album-title">${esc(album.title)}</span>
            <span class="album-sub">${album.year} · ${typeLabel(album.type)}</span>
          </span>
          <span class="chevron">›</span>
        </button>
      </div>`).join('');
    return `
      <div class="page">
        <section class="banner">
          <h2>Hi, Swifties</h2>
          <p>2006 – 2026 · 专辑博物馆</p>
        </section>
        <div style="height:12px"></div>
        ${list}
      </div>`;
  }

  function postCard(post) {
    const comments = commentsFor(post.id).length;
    return `
      <article class="card">
        <div class="post-head">
          <span class="avatar">👤</span>
          <span>
            <span class="post-author">${esc(post.author)}</span><br>
            <span class="post-time">${esc(post.time)}</span>
          </span>
          ${post.tag ? `<span class="tag-pill">${esc(post.tag)}</span>` : ''}
        </div>
        <p class="post-content">${esc(post.content)}</p>
        <div class="post-actions">
          <span>♡ ${post.likes}</span><span>💬 ${comments}</span><span>🔖 ${post.bookmarks}</span>
        </div>
      </article>`;
  }

  function renderCommunity() {
    const tags = ['全部', ...new Set(state.posts.map(p => p.tag).filter(Boolean))];
    const posts = communityTag === '全部'
      ? state.posts
      : state.posts.filter(p => p.tag === communityTag);
    const chips = tags.map(tag =>
      `<button class="chip ${communityTag === tag ? 'active' : ''}" data-tag="${esc(tag)}">${esc(tag)}</button>`).join('');
    return `
      <div class="page">
        <div class="chips">${chips}</div>
        <div id="post-list">${posts.map(postCard).join('') || '<div class="card fav-empty">还没有帖子，来发布第一条吧。</div>'}</div>
      </div>
      <button class="fab" data-compose aria-label="发帖">＋</button>`;
  }

  function renderNews() {
    const categories = ['全部', ...new Set(DATA.news.map(n => n.category))];
    const list = DATA.news.filter(n => newsCategory === '全部' || n.category === newsCategory);
    const chips = categories.map(cat => {
      const label = cat === '全部' ? '全部' : (DATA.news.find(n => n.category === cat)?.label || cat);
      return `<button class="chip ${newsCategory === cat ? 'active' : ''}" data-news="${esc(cat)}">${esc(label)}</button>`;
    }).join('');
    return `
      <div class="page">
        <div class="chips">${chips}</div>
        ${list.map(item => `
          <article class="card news-card">
            <div class="thumb">📰</div>
            <div>
              <h3 class="news-title">${esc(item.title)}${item.latest ? '<span class="latest">最新</span>' : ''}</h3>
              <p class="news-summary">${esc(item.summary)}</p>
              <div class="news-source">${esc(item.source)} · ${esc(item.date)}</div>
            </div>
          </article>`).join('')}
      </div>`;
  }

  function renderAlbumDetail(id) {
    const album = albumById(id);
    if (!album) return renderNotFound('专辑不存在');
    const fav = state.favorites.includes(album.id);
    const tracks = album.tracks.map(t =>
      `<li><span class="track-name">${esc(t.name)}</span><span class="track-time">${esc(t.time)}</span></li>`).join('');
    return `
      <div class="page">
        <section class="card detail-head">
          <h2>${esc(album.title)}</h2>
          <div class="meta-grid">
            <div class="meta-box"><b>年份</b>${album.year}</div>
            <div class="meta-box"><b>曲风</b>${esc(album.genre)}</div>
            <div class="meta-box"><b>时长</b>${esc(album.runtime)}</div>
            <div class="meta-box"><b>类型</b>${typeLabel(album.type)}</div>
          </div>
          <p class="form-note">${esc(album.background)}</p>
          <button class="btn secondary" data-fav="${album.id}">${fav ? '已收藏 ♥' : '收藏这张专辑'}</button>
        </section>
        <section class="card">
          <h3 class="section-title">曲目表</h3>
          <ol class="track-list">${tracks}</ol>
        </section>
      </div>`;
  }

  function renderPostDetail(id) {
    const post = postById(id);
    if (!post) return renderNotFound('帖子不存在');
    const comments = commentsFor(post.id);
    const commentHtml = comments.length ? comments.map(c => `
      <div class="card comment-item">
        <div class="comment-head">
          <span class="comment-author">${esc(c.author)}</span><span class="comment-time">${esc(c.time)}</span>
        </div>
        <div class="comment-text">${esc(c.content)}</div>
      </div>`).join('')
      : '<div class="card fav-empty">还没有评论，来抢沙发～</div>';
    return `
      <div class="page">
        ${postCard(post)}
        <section class="card">
          <h3 class="section-title">评论（${comments.length}）</h3>
          ${commentHtml}
          <form class="comment-form" id="comment-form">
            <input id="comment-input" placeholder="写下你的评论…" autocomplete="off">
            <button class="send" type="submit">发送</button>
          </form>
        </section>
      </div>`;
  }

  function renderProfile() {
    const account = currentAccount();
    const favAlbums = state.favorites.map(albumById).filter(Boolean);
    const entries = [
      ['🔖', `我的收藏（${state.favorites.length}）`],
      ['🎁', `心愿单周边（0）`],
      ['🎧', `听歌记录（0）`],
      ['🕘', '浏览历史（0）']
    ];
    return `
      <div class="page">
        <section class="card row">
          <span class="avatar" style="width:56px;height:56px">👤</span>
          <div>
            <div class="post-author">${esc(account?.nickname || '未登录')}</div>
            <div class="post-time">${esc(account?.email || '登录后同步收藏与记录')}</div>
          </div>
        </section>
        <section class="card">
          ${entries.map(([icon, title]) => `
            <div class="profile-entry">
              <span class="entry-main"><span class="entry-icon">${icon}</span>${esc(title)}</span>
              <span class="chevron">›</span>
            </div>`).join('')}
          <div class="profile-entry" id="logout-entry">
            <span class="entry-main"><span class="entry-icon">⎋</span>退出登录</span>
            <span class="chevron">›</span>
          </div>
        </section>
        <h3 class="section-title">我的收藏</h3>
        ${favAlbums.length ? `<div class="fav-grid">${favAlbums.map(album => `
          <div class="card row"><button class="album-row" data-album="${album.id}">
            <span class="cover">♪</span><span class="album-meta"><span class="album-title">${esc(album.title)}</span><span class="album-sub">${album.year}</span></span>
          </button></div>`).join('')}</div>`
        : '<div class="card fav-empty">还没有收藏专辑，去首页挑一张喜欢的唱片吧。</div>'}
      </div>`;
  }

  let authMode = 'login';
  function renderLogin() {
    if (currentAccount()) { navigate('/home'); return ''; }
    const isRegister = authMode === 'register';
    return `
      <div class="page">
        <section class="banner" style="min-height:120px">
          <h2>Hi, Swifties</h2>
          <p>登录继续浏览专辑、社区与评论</p>
        </section>
        <section class="card form-card" style="margin-top:16px">
          <h3 class="section-title">${isRegister ? '创建账号' : '登录继续'}</h3>
          <p class="form-note">本地记录账号与登录状态；接入后端后可实现密码验证与跨设备同步。</p>
          <form id="auth-form" class="form-card">
            ${isRegister ? `<div class="field"><label>昵称</label><input id="nickname" placeholder="Swiftie 昵称" autocomplete="off"></div>` : ''}
            <div class="field"><label>邮箱</label><input id="email" type="email" placeholder="name@example.com" autocomplete="off"></div>
            <div class="field"><label>密码</label><input id="password" type="password" placeholder="演示占位，未做安全校验"></div>
            <div class="error" id="auth-error"></div>
            <button class="btn" type="submit">${isRegister ? '注册并登录' : '登录'}</button>
          </form>
          <button class="link-btn" id="auth-switch" type="button">${isRegister ? '已有账号，去登录' : '没有账号，去注册'}</button>
        </section>
      </div>`;
  }

  function renderNotFound(message) {
    return `<div class="page"><section class="card fav-empty">${esc(message)}</section></div>`;
  }

  function bindCommonEvents() {
    app.querySelectorAll('[data-nav]').forEach(btn => btn.addEventListener('click', () => navigate(btn.dataset.nav)));
    app.querySelectorAll('[data-album]').forEach(btn => btn.addEventListener('click', () => navigate('/album/' + btn.dataset.album)));
    app.querySelectorAll('[data-tag]').forEach(btn => btn.addEventListener('click', () => { communityTag = btn.dataset.tag; render(); }));
    app.querySelectorAll('[data-news]').forEach(btn => btn.addEventListener('click', () => { newsCategory = btn.dataset.news; render(); }));
    app.querySelectorAll('[data-fav]').forEach(btn => btn.addEventListener('click', () => {
      const id = btn.dataset.fav;
      state.favorites = state.favorites.includes(id) ? state.favorites.filter(x => x !== id) : state.favorites.concat(id);
      saveFavorites(); render();
    }));

    const composeBtn = app.querySelector('[data-compose]');
    if (composeBtn) composeBtn.addEventListener('click', () => navigate('/compose'));

    const authForm = document.getElementById('auth-form');
    if (authForm) authForm.addEventListener('submit', e => {
      e.preventDefault();
      const email = document.getElementById('email').value.trim();
      const password = document.getElementById('password').value;
      const nicknameInput = document.getElementById('nickname');
      const nickname = nicknameInput ? nicknameInput.value.trim() : '';
      const error = document.getElementById('auth-error');
      const emailOk = /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email);
      if (!emailOk || !password) { error.textContent = '请填写有效邮箱和密码'; return; }

      if (authMode === 'register') {
        if (!nickname) { error.textContent = '请填写昵称'; return; }
        if (state.accounts.some(a => a.email === email)) { error.textContent = '该邮箱已注册'; return; }
        state.accounts.push({ email, nickname, password });
        saveAccounts();
        state.loggedInEmail = email;
        localStorage.setItem(STORAGE.loggedIn, email);
        navigate('/home');
      } else {
        const match = state.accounts.find(a => a.email === email && a.password === password);
        if (!match) { error.textContent = '邮箱或密码不正确'; return; }
        state.loggedInEmail = email;
        localStorage.setItem(STORAGE.loggedIn, email);
        navigate('/home');
      }
    });

    const switchBtn = document.getElementById('auth-switch');
    if (switchBtn) switchBtn.addEventListener('click', () => { authMode = authMode === 'register' ? 'login' : 'register'; render(); });

    const logout = document.getElementById('logout-entry');
    if (logout) logout.addEventListener('click', () => {
      state.accounts = state.accounts;
      state.loggedInEmail = null;
      localStorage.removeItem(STORAGE.loggedIn);
      navigate('/login');
    });

    const commentForm = document.getElementById('comment-form');
    if (commentForm) commentForm.addEventListener('submit', e => {
      e.preventDefault();
      const input = document.getElementById('comment-input');
      const text = input.value.trim();
      if (!text) return;
      const account = currentAccount();
      state.comments.unshift({
        id: 'comment-' + Date.now(), postId: routeParts()[1], author: account?.nickname || 'Swiftie_13',
        time: '刚刚', likes: 0, content: text
      });
      saveComments(); render();
    });

    const composeForm = document.getElementById('compose-form');
    if (composeForm) composeForm.addEventListener('submit', e => {
      e.preventDefault();
      const account = currentAccount();
      if (!account) { navigate('/login'); return; }
      const tag = document.getElementById('compose-tag').value;
      const content = document.getElementById('compose-content').value.trim();
      if (!content) { document.getElementById('compose-error').textContent = '写点内容再发布吧'; return; }
      state.posts.unshift({
        id: 'post-' + Date.now(), author: account.nickname, time: '刚刚', tag, likes: 0,
        comments: 0, bookmarks: 0, content
      });
      savePosts(); navigate('/community');
    });
  }

  function renderCompose() {
    const account = currentAccount();
    if (!account) return `
      <div class="page"><section class="card">
        <h3 class="section-title">请先登录</h3>
        <p class="form-note">登录后可以发布帖子并评论其他 Swiftie。</p>
        <button class="btn" data-goto-login>去登录</button>
      </section></div>`;
    const tags = ['专辑', '巡演', '歌曲'];
    return `
      <div class="page">
        <section class="card form-card">
          <h3 class="section-title">发帖</h3>
          <form id="compose-form" class="form-card">
            <div class="field"><label>话题标签</label>
              <select id="compose-tag">${tags.map(t => `<option>${t}</option>`).join('')}</select>
            </div>
            <div class="field"><label>正文</label>
              <textarea id="compose-content" placeholder="分享你的 Swiftie 心情、演唱会回忆或专辑感想…"></textarea>
            </div>
            <div class="error" id="compose-error"></div>
            <p class="form-note">帖子发布后保存在本机；接入后端后可同步到账号下。</p>
            <button class="btn" type="submit">发布</button>
          </form>
        </section>
      </div>`;
  }

  function render() {
    const parts = routeParts();
    const root = parts[0] || 'home';
    let body = '';
    let active = root;
    let title = 'Hi, Swifties';
    let showNav = !!currentAccount();

    if (root === 'album' && parts[1]) { body = renderAlbumDetail(parts[1]); active = 'home'; title = '专辑详情'; }
    else if (root === 'post' && parts[1]) { body = renderPostDetail(parts[1]); active = 'community'; title = '帖子'; }
    else if (root === 'community') body = renderCommunity();
    else if (root === 'news') body = renderNews();
    else if (root === 'profile') body = renderProfile();
    else if (root === 'compose') { body = renderCompose(); showNav = true; active = 'community'; }
    else if (root === 'login') { body = renderLogin(); showNav = false; }
    else body = renderHome();

    const canBack = ['album', 'post'].includes(root);
    app.innerHTML = `
      <header class="topbar">
        ${canBack ? '<button class="back" id="back-btn">‹</button>' : '<span></span>'}
        <h1>${esc(title)}</h1><span class="right">Swifties</span>
      </header>
      ${body}
      ${showNav ? renderNav(active) : ''}`;

    const back = document.getElementById('back-btn');
    if (back) back.addEventListener('click', () => history.back());
    const gotoLogin = document.querySelector('[data-goto-login]');
    if (gotoLogin) gotoLogin.addEventListener('click', () => navigate('/login'));
    bindCommonEvents();
    window.scrollTo(0, 0);
  }

  window.addEventListener('hashchange', render);
  render();
})();
