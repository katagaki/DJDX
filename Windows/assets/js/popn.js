const basePath = '/game/popn/popn29';
const verAll = '-1';

async function fetchPopnScoreData(basePath, verAll) {
    const maxLevel = 50;
    const workerCount = 3;

    async function fetchDoc(url) {
        const response = await fetch(url, { method: 'GET', credentials: 'same-origin' });
        const finalURL = response.url || '';
        if (finalURL.indexOf('/error/') !== -1 || finalURL.indexOf('login.html') !== -1) {
            const match = finalURL.match(/[?&]err=([0-9]+)/);
            throw { sentinel: match ? match[1] : 'server' };
        }
        if (!response.ok) { throw new Error('HTTP ' + response.status); }
        const html = await response.text();
        return new DOMParser().parseFromString(html, 'text/html');
    }

    function text(el) {
        return el ? el.textContent.replace(/\s+/g, ' ').trim() : '';
    }

    function imageCode(img, pattern) {
        if (!img) { return ''; }
        const match = (img.getAttribute('src') || '').match(pattern);
        return match ? match[1] : '';
    }

    function scoreCell(cell) {
        const imgs = cell.querySelectorAll('img');
        let medal = '';
        let rank = '';
        imgs.forEach(function(img) {
            medal = medal || imageCode(img, /meda_([a-z]+)\.png/);
            rank = rank || imageCode(img, /rank_([a-z0-9_]+)\.png/);
        });
        const digits = text(cell).replace(/[^0-9]/g, '');
        if (!digits && !medal && !rank) { throw new Error('Invalid score cell'); }
        return { score: digits ? parseInt(digits, 10) : 0, medal: medal || 'none', rank: rank || 'none' };
    }

    function absoluteURL(img) {
        if (!img) { return ''; }
        try { return new URL(img.getAttribute('src') || '', location.href).href; } catch (e) { return ''; }
    }

    function parseProfile(doc) {
        const profile = { name: '', popnClass: '', popnClassIcon: '' };
        doc.querySelectorAll('div.st_box div.item').forEach(function(item) {
            const value = item.nextElementSibling;
            if (!profile.name && text(item).indexOf('プレーヤー名') !== -1 && value) {
                profile.name = text(value);
            }
        });
        doc.querySelectorAll('div.st_box ul li').forEach(function(li) {
            const label = li.querySelector('p');
            const value = li.querySelector('div');
            if (!profile.name && label && value && text(label).indexOf('プレーヤー名') !== -1) {
                profile.name = text(value);
            }
        });
        const classEl = doc.querySelector('#popnclass');
        if (classEl) {
            const value = parseFloat(text(classEl));
            if (!isNaN(value)) { profile.popnClass = value.toFixed(2); }
            profile.popnClassIcon = absoluteURL(classEl.querySelector('img'));
        }
        return profile;
    }

    function parseLevelPage(doc, level) {
        const rows = [];
        const legacyRows = doc.querySelectorAll('ul.mu_list_table > li');
        if (legacyRows.length > 0) {
            legacyRows.forEach(function(li, index) {
                if (index === 0 && !li.querySelector('a')) { return; }
                const music = li.querySelector('div.col_music_lv');
                const scoreEl = li.querySelector('div.col_ex_lv');
                if (!music || !scoreEl) { throw new Error('Invalid level row'); }
                const link = music.querySelector('a');
                const subDivs = music.querySelectorAll('div');
                const cell = scoreCell(scoreEl);
                rows.push({
                    song: songID(link), title: text(link),
                    genre: text(subDivs[0]),
                    artist: text(subDivs[1]),
                    difficulty: text(li.querySelector('div.col_normal_lv')),
                    level: parseInt(text(li.querySelector('div.col_hyper_lv')), 10),
                    score: cell.score, medal: cell.medal, rank: cell.rank
                });
            });
            return rows;
        }
        doc.querySelectorAll('ul.mu_list_lv_table > li').forEach(function(li) {
            if (li.classList.contains('st_th')) { return; }
            const cells = li.children;
            if (cells.length < 4) { throw new Error('Invalid level row'); }
            const link = cells[0].querySelector('a');
            const paras = cells[0].querySelectorAll('p');
            const cell = scoreCell(cells[3]);
            rows.push({
                song: songID(link), title: text(link),
                genre: text(paras[0]),
                artist: text(paras[1]),
                difficulty: text(cells[1]),
                level: parseInt(text(cells[2]), 10),
                score: cell.score, medal: cell.medal, rank: cell.rank
            });
        });
        return rows;
    }

    function songID(link) {
        const id = link && new URL(link.getAttribute('href'), location.href).searchParams.get('no');
        if (!id || !text(link)) { throw new Error('Missing song identity'); }
        return id;
    }

    function parseSongPage(doc) {
        const rows = [];
        const difficulties = ['でっかポップ君', 'EASY', 'NORMAL', 'HYPER', 'EX'];
        doc.querySelectorAll('ul.mu_list_table > li').forEach(function(li) {
            if (li.classList.contains('st_th')) { return; }
            const cells = li.children;
            if (cells.length < 6) { throw new Error('Invalid song row'); }
            const link = cells[0].querySelector('a');
            const song = songID(link);
            const paras = cells[0].querySelectorAll('p');
            difficulties.forEach(function(difficulty, index) {
                const cell = cells[index + 1];
                if (text(cell.querySelector('p') || cell) === '-') { return; }
                rows.push({
                    song: song, title: text(link), genre: text(paras[0]), artist: text(paras[1]),
                    difficulty: difficulty, level: 0, ...scoreCell(cell)
                });
            });
        });
        return rows;
    }

    function totalPages(doc) {
        const last = doc.querySelector('select#s_page option:last-child');
        if (!last) { return 1; }
        const value = Number(last.getAttribute('value'));
        if (!last.getAttribute('value') || !Number.isInteger(value) || value < 0) {
            throw new Error('Invalid page count');
        }
        return value + 1;
    }

    function pageURL(level, page) {
        const path = level ? 'mu_lv.html' : 'mu_top.html';
        return basePath + '/playdata/' + path + '?page=' + page + '&version=' + verAll
            + '&bemani=0&category=0&keyword=' + (level ? '&lv=' + level : '') + '&sort=music&sort_type=up';
    }

    function progress(done, total) {
        if (window.ipc) {
            window.ipc.postMessage(JSON.stringify({type: 'progress', pages: done}));
        }
    }

    const profile = parseProfile(await fetchDoc(basePath + '/playdata/index.html'));
    if (!profile.name) { throw new Error('Missing profile'); }
    const charts = new Map();
    const highCheers = basePath.endsWith('/popn29');
    const total = maxLevel + (highCheers ? 1 : 0);
    let levelsDone = 0;
    let nextLevel = 1;
    let stopped = false;

    async function scrape(level) {
        const seen = new Set();
        let pages = 1;
        for (let page = 0; page < pages; page++) {
            if (stopped) { return; }
            let rows;
            for (let attempt = 0; ; attempt++) {
                try {
                    const doc = await fetchDoc(pageURL(level, page));
                    if (page === 0) { pages = totalPages(doc); }
                    rows = level ? parseLevelPage(doc, level) : parseSongPage(doc);
                    if (!rows.length) { throw new Error('Missing page'); }
                    break;
                } catch (error) {
                    if (error.sentinel || attempt === 2 || stopped) { throw error; }
                    await new Promise(resolve => setTimeout(resolve, 600 * (attempt + 1)));
                }
            }
            for (const row of rows) {
                const difficulty = row.difficulty.toUpperCase();
                row.difficulty = difficulty === 'LIGHT' ? 'EASY' : difficulty;
                if (level && (row.level !== level || !['EASY', 'NORMAL', 'HYPER', 'EX'].includes(row.difficulty))) {
                    throw new Error('Unexpected chart');
                }
                const key = row.song + '|' + row.difficulty;
                if (seen.has(key) || (level && charts.has(key))) { throw new Error('Repeated chart'); }
                seen.add(key);
                delete row.song;
                if (!charts.has(key)) { charts.set(key, row); }
            }
            progress(levelsDone, total);
        }
        progress(++levelsDone, total);
    }

    async function worker() {
        while (!stopped && nextLevel <= maxLevel) {
            await scrape(nextLevel++);
        }
    }

    try {
        await Promise.all(Array.from({ length: workerCount }, worker));
        if (highCheers) { await scrape(0); }
    } finally {
        stopped = true;
    }
    const rows = Array.from(charts.values());
    return JSON.stringify({ profile: profile, rows: rows });
}

try {
    return await fetchPopnScoreData(basePath, verAll);
} catch (error) {
    if (error && error.sentinel) { return 'ERR:' + error.sentinel; }
    return 'ERR:network';
}
