// Compatibilidade ampliada (rodada 10): IndexedDB na memória, eventos, propriedades de elementos, document.implementation, etc.
const vm = require('vm'), fs = require('fs');
const base = fs.readFileSync('teste.js', 'utf8'); eval(base.slice(base.indexOf('function parse(h)'), base.indexOf('function rodar(')));
const erros = []; const ctx = vm.createContext({});
ctx.__parse = h => JSON.stringify(parse(h)); ctx.__erro = m => erros.push(m); ctx.__fim = () => {}; ctx.__acordar = () => {}; ctx.__aviso = () => {}; ctx.__pedir = () => {};
ctx.__pagina = { href: 'https://site.com/', protocolo: 'https:', host: 'site.com', agente: 'UA', plataforma: 'iPhone', toque: true, largura: 375, altura: 812, escala: 2, escuro: false };
for (const f of ['moderno.js', 'ambiente.js', 'extra.js']) vm.runInContext(fs.readFileSync(f, 'utf8'), ctx);
ctx.__iniciar(JSON.stringify(parse('<html><body><div id="a">x</div><button id="b">b</button></body></html>')));
const ev = s => vm.runInContext(s, ctx);
let falhas = 0; const ok = (c, m) => { if (!c) { falhas++; console.log('FALHOU:', m); } else console.log('ok:', m); };
async function espera(p) {
  let feito = false, val, err;
  p.then(v => { feito = true; val = v; }, e => { feito = true; err = e; });
  ev('__vivo()');
  for (let i = 0; i < 600 && !feito; i++) { await new Promise(r => setTimeout(r, 2)); ev('__tick()'); }
  if (!feito) throw new Error('travou (promessa não resolveu)');
  if (err) throw err; return val;
}
const rodar = async (cod) => espera(ev('(async()=>{' + cod + '})()'));
const igual = (a, b, m) => ok(JSON.stringify(a) === JSON.stringify(b), m + ' (' + JSON.stringify(a) + ')');

ev(`
  function req(r) { return new Promise(function (res, rej) { r.onsuccess = function () { res(r.result); }; r.onerror = function (e) { e.preventDefault(); rej(r.error); }; }); }
  function fim(t) { return new Promise(function (res, rej) { t.oncomplete = function () { res('complete'); }; t.onabort = function () { rej(t.error || new Error('abort')); }; }); }
  function abrir(nome, ver, up) { var r = indexedDB.open(nome, ver); if (up) r.onupgradeneeded = function (e) { up(r.result, e, r.transaction); }; return req(r); }
  function nomeErro(p) { return p.then(function () { return 'sem erro'; }, function (e) { return e && e.name; }); }
`);

(async () => {
  // ---------- IndexedDB ----------
  ok(ev('indexedDB instanceof IDBFactory && typeof IDBKeyRange.bound === "function"'), 'indexedDB e IDBKeyRange existem');
  igual(await rodar(`
    var up = [];
    var db = await abrir('t1', 1, function (d, e) { up.push(e.oldVersion + '>' + e.newVersion); var s = d.createObjectStore('pessoas', { keyPath: 'id' }); s.createIndex('porNome', 'nome'); s.createIndex('porEmail', 'email', { unique: true }); d.createObjectStore('conf'); d.createObjectStore('auto', { autoIncrement: true }); });
    return [db.name, db.version, Array.from(db.objectStoreNames), up, db instanceof IDBDatabase];
  `), ['t1', 1, ['auto', 'conf', 'pessoas'], ['0>1'], true], 'open com upgrade cria lojas');

  igual(await rodar(`
    var db = await abrir('t1', 1);
    var t = db.transaction('pessoas', 'readwrite'), s = t.objectStore('pessoas');
    await req(s.put({ id: 2, nome: 'Bia', email: 'b@x' })); await req(s.put({ id: 1, nome: 'Ana', email: 'a@x' })); await req(s.add({ id: 3, nome: 'Caio', email: 'c@x' }));
    var f = await fim(t);
    var t2 = db.transaction('pessoas'), s2 = t2.objectStore('pessoas');
    var um = await req(s2.get(1)), todos = await req(s2.getAll()), ks = await req(s2.getAllKeys()), n = await req(s2.count()), vazio = await req(s2.get(99));
    return [f, um.nome, todos.map(function (p) { return p.nome; }), ks, n, vazio === undefined];
  `), ['complete', 'Ana', ['Ana', 'Bia', 'Caio'], [1, 2, 3], 3, true], 'put/add/get/getAll/getAllKeys/count e ordem por chave');

  igual(await rodar(`
    var db = await abrir('t1', 1), t = db.transaction('pessoas', 'readwrite'), s = t.objectStore('pessoas');
    var r = s.add({ id: 1, nome: 'Dup' }); var ab = nomeErro(fim(t)); var erro = await new Promise(function (res) { r.onerror = function () { res(r.error.name); }; }); ab = await ab;
    var l = await req(db.transaction('pessoas').objectStore('pessoas').get(1));
    return [erro, ab, l.nome];
  `), ['ConstraintError', 'ConstraintError', 'Ana'], 'add duplicado dá ConstraintError e aborta a transação sem alterar os dados');

  igual(await rodar(`
    var db = await abrir('t1', 1), t = db.transaction('pessoas', 'readwrite'), s = t.objectStore('pessoas');
    s.put({ id: 9, nome: 'Zed', email: 'z@x' }); s.delete(1); t.abort();
    try { await fim(t); } catch (e) {}
    var s2 = db.transaction('pessoas').objectStore('pessoas');
    return [await req(s2.count()), (await req(s2.get(1))).nome, (await req(s2.get(9))) === undefined];
  `), [3, 'Ana', true], 'abort desfaz put e delete');

  igual(await rodar(`
    var db = await abrir('t1', 1), s = db.transaction('pessoas').objectStore('pessoas');
    var mesmo = s.index('porNome') === s.index('porNome'), unico = s.index('porNome').unique, tem = s.indexNames.contains('porEmail');
    var porNome = await req(s.index('porNome').get('Bia')), ks = await req(s.index('porNome').getAllKeys()), ch = await req(s.index('porEmail').getKey('c@x'));
    var dup = db.transaction('pessoas', 'readwrite'); var e = await nomeErro(req(dup.objectStore('pessoas').put({ id: 7, nome: 'X', email: 'a@x' })));
    return [porNome.id, ks, ch, e, mesmo, unico, tem];
  `), [2, [1, 2, 3], 3, 'ConstraintError', true, false, true], 'índices: get, getAllKeys, unique');

  igual(await rodar(`
    var db = await abrir('t1', 1), s = db.transaction('pessoas').objectStore('pessoas'), out = [];
    var c = await req(s.openCursor());
    while (c) { out.push(c.key + ':' + c.value.nome); c.continue(); c = await req(c.request); }
    var out2 = [], c2 = await req(s.openCursor(null, 'prev'));
    while (c2) { out2.push(c2.primaryKey); c2.continue(); c2 = await req(c2.request); }
    var out3 = [], c3 = await req(s.openKeyCursor(IDBKeyRange.lowerBound(2)));
    while (c3) { out3.push(c3.key); c3.continue(); c3 = await req(c3.request); }
    var out4 = [], c4 = await req(s.index('porNome').openCursor(IDBKeyRange.bound('Ana', 'Bia')));
    while (c4) { out4.push(c4.key + '>' + c4.primaryKey); c4.advance(1); c4 = await req(c4.request); }
    return [out, out2, out3, out4];
  `), [['1:Ana', '2:Bia', '3:Caio'], [3, 2, 1], [2, 3], ['Ana>1', 'Bia>2']], 'cursores: next, prev, key cursor com faixa, índice com advance');

  igual(await rodar(`
    var db = await abrir('t1', 1), t = db.transaction('pessoas', 'readwrite'), s = t.objectStore('pessoas');
    var c = await req(s.openCursor());
    c.update({ id: 1, nome: 'Ana2', email: 'a@x' }); c.continue(); c = await req(c.request); c.delete();
    await fim(t);
    var s2 = db.transaction('pessoas').objectStore('pessoas');
    return [(await req(s2.get(1))).nome, (await req(s2.get(2))) === undefined, await req(s2.count())];
  `), ['Ana2', true, 2], 'cursor.update e cursor.delete');

  igual(await rodar(`
    var db = await abrir('t1', 1), t = db.transaction(['conf', 'auto'], 'readwrite');
    var c = t.objectStore('conf'), a = t.objectStore('auto');
    await req(c.put('azul', 'tema')); var k1 = await req(a.add({ x: 1 })), k2 = await req(a.add({ x: 2 })), k3 = await req(a.put({ x: 3 }, 10)), k4 = await req(a.add({ x: 4 }));
    var tema = await req(c.get('tema'));
    var lido = await req(a.get(k1)); lido.x = 99; var de_novo = await req(a.get(k1));
    return [tema, k1, k2, k3, k4, de_novo.x];
  `), ['azul', 1, 2, 10, 11, 1], 'chaves fora da linha, autoIncrement e valores clonados');

  igual(await rodar(`
    var db = await abrir('t1', 1), s = db.transaction('pessoas', 'readonly').objectStore('pessoas');
    var e1; try { s.put({ id: 5 }); } catch (e) { e1 = e.name; }
    var e2; try { db.transaction('naoexiste'); } catch (e) { e2 = e.name; }
    var t = db.transaction('pessoas'); await fim(t); var e3; try { t.objectStore('pessoas').get(1); } catch (e) { e3 = e.name; }
    var e4; try { db.transaction('pessoas', 'readwrite').objectStore('pessoas').put({ nome: 'sem id' }); } catch (e) { e4 = e.name; }
    return [e1, e2, e3, e4];
  `), ['ReadOnlyError', 'NotFoundError', 'InvalidStateError', 'DataError'], 'erros síncronos: somente leitura, loja inexistente, transação encerrada, chave ausente');

  igual(await rodar(`
    var ups = [];
    var db = await abrir('t1', 3, function (d, e, vt) { ups.push(e.oldVersion + '>' + e.newVersion); d.createObjectStore('nova'); vt.objectStore('pessoas').createIndex('porId2', 'id'); });
    var s = db.transaction('pessoas').objectStore('pessoas'), nomeAna = (await req(s.get(1))).nome, nIdx = s.indexNames.length;
    var menor = await new Promise(function (res) { var r = indexedDB.open('t1', 1); r.onerror = function (e) { e.preventDefault(); res(r.error.name); }; });
    return [db.version, ups, Array.from(db.objectStoreNames).indexOf('nova') >= 0, nomeAna, nIdx, menor];
  `), [3, ['1>3'], true, 'Ana2', 3, 'VersionError'], 'subir a versão mantém os dados; versão menor dá VersionError');

  igual(await rodar(`
    var db = await abrir('t2', 1, function (d) { var s = d.createObjectStore('l', { keyPath: 'id' }); s.createIndex('tags', 'tags', { multiEntry: true }); });
    var t = db.transaction('l', 'readwrite'), s = t.objectStore('l');
    s.put({ id: 1, tags: ['a', 'b'] }); s.put({ id: 2, tags: ['b', 'c'] }); await fim(t);
    var s2 = db.transaction('l').objectStore('l'), b = await req(s2.index('tags').getAllKeys('b')), todos = await req(s2.index('tags').getAll());
    return [b, todos.length];
  `), [[1, 2], 4], 'índice multiEntry');

  igual(await rodar(`
    var db = await abrir('t3', 1, function (d) { d.createObjectStore('l'); });
    var t = db.transaction('l', 'readwrite'), s = t.objectStore('l');
    [5, 'b', 'a', 1, [1], new Date(0), 3.5].forEach(function (k, i) { s.put(i, k); });
    var ks = await req(s.getAllKeys());
    var r = await req(s.getAll(IDBKeyRange.bound(1, 'a')));
    var n = await req(s.count(IDBKeyRange.upperBound(5, true)));
    await req(s.clear()); var depois = await req(s.count());
    return [ks.map(function (k) { return k instanceof Date ? 'date' : Array.isArray(k) ? 'arr' : k; }), r, n, depois, indexedDB.cmp(2, 'a'), indexedDB.cmp([1], 'z'), indexedDB.cmp('b', 'a'), IDBKeyRange.bound(1, 5).includes(3), IDBKeyRange.lowerBound(1, true).includes(1)];
  `), [[1, 3.5, 5, 'date', 'a', 'b', 'arr'], [3, 6, 0, 5, 2], 2, 0, -1, 1, 1, true, false], 'ordem das chaves (número < data < texto < lista), faixas, clear e cmp');

  // addEventListener nos pedidos (como a biblioteca idb faz) e eventos que sobem até o banco
  igual(await rodar(`
    var log = [];
    var r = indexedDB.open('t4', 1);
    r.addEventListener('upgradeneeded', function () { log.push('up'); r.result.createObjectStore('l', { keyPath: 'id' }); });
    var db = await new Promise(function (res) { r.addEventListener('success', function () { log.push('ok'); res(r.result); }); });
    db.onerror = function (e) { log.push('db.onerror:' + e.target.error.name); e.preventDefault(); };
    var t = db.transaction('l', 'readwrite'); t.oncomplete = function () { log.push('complete'); };
    t.objectStore('l').add({ id: 1 }); var a2 = t.objectStore('l').add({ id: 1 });
    a2.addEventListener('error', function () { log.push('req.error'); });
    await new Promise(function (res) { t.addEventListener('complete', res); });
    return log;
  `), ['up', 'ok', 'req.error', 'db.onerror:ConstraintError', 'complete'], 'addEventListener nos pedidos; erro sobe do pedido ao banco; preventDefault mantém a transação');

  igual(await rodar(`
    var antes = (await indexedDB.databases()).map(function (d) { return d.name; }).sort();
    await new Promise(function (res) { var r = indexedDB.deleteDatabase('t4'); r.onsuccess = function () { res(); }; });
    var depois = (await indexedDB.databases()).map(function (d) { return d.name; }).sort();
    var db = await abrir('t4', 1, function (d) { d.createObjectStore('l'); });
    var n = await req(db.transaction('l').objectStore('l').count());
    return [antes.indexOf('t4') >= 0, depois.indexOf('t4') < 0, n];
  `), [true, true, 0], 'databases() e deleteDatabase apagam os dados');

  igual(await rodar(`
    var db = await abrir('t5', 1, function (d) { var s = d.createObjectStore('l', { keyPath: 'a.b' }); });
    var t = db.transaction('l', 'readwrite'); var s = t.objectStore('l');
    var k = await req(s.put({ a: { b: 'x' }, v: 1 }));
    var g = await req(s.get('x'));
    var e; try { s.put({ f: function () {} , a: { b: 'y' } }); } catch (x) { e = x.name; }
    return [k, g.v, e, s.keyPath, s.autoIncrement, s.transaction === t, s.name];
  `), ['x', 1, 'DataCloneError', 'a.b', false, true, 'l'], 'keyPath com ponto, DataCloneError e propriedades da loja');

  // ---------- eventos e interfaces ----------
  ok(ev('new ClipboardEvent("copy") instanceof Event && new DragEvent("drop").dataTransfer === null && new TransitionEvent("transitionend", {propertyName:"x"}).propertyName === "x"'), 'ClipboardEvent, DragEvent e TransitionEvent');
  ok(ev('new ProgressEvent("progress", {loaded: 3, total: 4}).loaded === 3 && new CloseEvent("close", {code: 1000}).code === 1000 && new SubmitEvent("submit").submitter === null'), 'ProgressEvent, CloseEvent e SubmitEvent');
  ok(ev('typeof Touch === "function" && new CompositionEvent("compositionend", {data: "ã"}).data === "ã"'), 'Touch e CompositionEvent');
  ok(ev('localStorage instanceof Storage && !({} instanceof Storage) && performance instanceof Performance'), 'instanceof Storage e Performance');
  ok(ev('performance.mark("m") instanceof PerformanceMark && performance.getEntriesByType("navigation")[0] instanceof PerformanceNavigationTiming'), 'instanceof PerformanceMark e PerformanceNavigationTiming');

  // ---------- elementos ----------
  igual(ev(`(function () {
    var d = document.createElement('div'), a = document.createElement('a'), b = document.getElementById('b');
    var r = [d.tabIndex, b.tabIndex]; d.tabIndex = 3; r.push(d.tabIndex, d.getAttribute('tabindex'));
    a.setAttribute('href', '/x'); r.push(a.tabIndex, a.draggable, d.draggable);
    d.lang = 'pt'; d.dir = 'rtl'; r.push(d.getAttribute('lang'), d.dir, d.inert); d.inert = true; r.push(d.hasAttribute('inert'));
    r.push(d.contentEditable, d.isContentEditable); d.contentEditable = 'true'; r.push(d.isContentEditable, d.firstChild === null);
    r.push(d.translate, d.spellcheck, d.offsetTop, d.shadowRoot, d.ariaLabel); d.ariaLabel = 'oi'; r.push(d.getAttribute('aria-label'));
    return r; })()`), [-1, 0, 3, '3', 0, true, false, 'pt', 'rtl', false, true, 'inherit', false, true, true, true, true, 0, null, null, 'oi'], 'tabIndex, draggable, lang, dir, inert, contentEditable, shadowRoot nulo e ARIA');
  ok(ev('var __h = document.createElement("div").attachShadow({mode:"open"}); __h.host.shadowRoot === __h && __h instanceof ShadowRoot'), 'attachShadow continua funcionando e vira ShadowRoot');

  // ---------- documento ----------
  igual(ev(`(function () {
    var d = document.implementation.createHTMLDocument('titulo');
    d.body.innerHTML = '<p id="q">oi <b>mundo</b></p>';
    return [d.title, d.body.querySelector('#q').textContent, d !== document, d.documentElement.tagName.toLowerCase(), document.implementation instanceof DOMImplementation, typeof document.elementsFromPoint, document.caretRangeFromPoint(1, 1)];
  })()`), ['titulo', 'oi mundo', true, 'html', true, 'function', null], 'document.implementation.createHTMLDocument');

  // ---------- URL.createObjectURL ----------
  ev('var __blob = new Blob(["olá"], { type: "text/plain" }); var __u = URL.createObjectURL(__blob);');
  ok(ev('/^blob:/.test(__u)'), 'URL.createObjectURL devolve blob:');
  ok((await espera(ev('fetch(__u).then(function (r) { return r.text(); })'))) === 'olá', 'fetch de blob: devolve o conteúdo');
  ev('URL.revokeObjectURL(__u)');
  ok((await espera(ev('fetch(__u).then(function () { return "ok"; }, function () { return "falhou"; })'))) === 'falhou', 'blob revogado falha');

  // ---------- DOMMatrix / streams / clipboard ----------
  ok(ev('new DOMMatrix("matrix(1,0,0,1,10,20)").e === 10 && new DOMMatrix().isIdentity && new DOMMatrix().translate(5, 6).f === 6 && new DOMMatrix("none").isIdentity'), 'DOMMatrix 2D');
  ok(ev('new CountQueuingStrategy({highWaterMark: 3}).highWaterMark === 3 && new ByteLengthQueuingStrategy({highWaterMark: 1}).size(new Uint8Array(4)) === 4'), 'estratégias de fila');
  ok(ev('new ReadableStream({start(c){c.close()}}).getReader() instanceof ReadableStreamDefaultReader'), 'ReadableStreamDefaultReader');
  ok((await espera(ev('navigator.clipboard.read().then(function (a) { return Array.isArray(a); })'))) === true, 'clipboard.read');

  // ---------- fetch: Response, Blob, File, FormData ----------
  igual(await rodar(`
    var r = new Response(new ReadableStream({ start: function (c) { c.enqueue(new TextEncoder().encode('ol')); c.enqueue(new TextEncoder().encode('á')); c.close(); } }));
    var t = await r.text();
    var rs = new Response('texto'); var corpo = rs.body; var rd = corpo.getReader(); var parte = await rd.read();
    var nulo = new Response(null).body;
    var j = await Response.json({ a: 1 }).json(); var tipoJson = Response.json({}).headers.get('content-type');
    var origem = new Response(new ReadableStream({ start: function (c) { c.enqueue(new TextEncoder().encode('dupla')); c.close(); } }));
    var copia = origem.clone(); var a = await origem.text(), b = await copia.text();
    var pedacos = []; var rd2 = new Response('xyz').body.getReader(); for (;;) { var x = await rd2.read(); if (x.done) break; pedacos.push(x.value.length); }
    return [t, parte.value.length, nulo, j.a, tipoJson, a, b, pedacos];
  `), ['olá', 5, null, 1, 'application/json', 'dupla', 'dupla', [3]], 'Response aceita stream, tem body em stream, clone usa tee e json() ganha content-type');
  igual(await rodar(`
    var bin = new Blob([new Uint8Array([0, 255, 128, 7]), 'é']);
    var ab = new Uint8Array(await bin.arrayBuffer());
    var fatia = bin.slice(-3), meio = bin.slice(1, 3, 'application/x-teste');
    var lido = []; var rd = bin.stream().getReader(); for (;;) { var x = await rd.read(); if (x.done) break; lido.push(x.value.length); }
    var viaResp = new Uint8Array(await new Response(new Blob([new Uint8Array([9, 8, 7])])).arrayBuffer());
    return [bin.size, Array.from(ab), fatia.size, meio.size, meio.type, lido, Array.from(viaResp), await new Blob(['a', new Blob(['b']), new Uint8Array([99])]).text()];
  `), [6, [0, 255, 128, 7, 195, 169], 3, 2, 'application/x-teste', [6], [9, 8, 7], 'abc'], 'Blob guarda bytes: tamanho, arrayBuffer, slice, stream e blobs dentro de blobs');
  igual(ev(`(function () {
    var f = new File(['abc'], 'a.txt', { type: 'Text/Plain', lastModified: 5 });
    var fd = new FormData(); fd.append('x', '1'); fd.append('x', '2'); fd.append('arq', new Blob(['zz'])); fd.append('outro', f, 'novo.txt'); fd.set('x', '9');
    var pares = []; for (var par of fd) pares.push(par[0] + '=' + (typeof par[1] === 'string' ? par[1] : par[1].name));
    var chaves = Array.from(fd.keys()).join(','), todos = fd.getAll('x');
    return [f.name, f.lastModified, f.type, f instanceof Blob, f instanceof File, f.size, pares, chaves, todos, fd.get('arq') instanceof File];
  })()`), ['a.txt', 5, 'text/plain', true, true, 3, ['x=9', 'arq=blob', 'outro=novo.txt'], 'x,arq,outro', ['9'], true], 'File e FormData: nome, iteração, getAll, set na mesma posição');
  ok((await rodar(`var r = new Response('a=1&b=dois', { headers: { 'content-type': 'application/x-www-form-urlencoded' } }); var f = await r.formData(); return f.get('b');`)) === 'dois', 'Response.formData() lê application/x-www-form-urlencoded');

  // ---------- interfaces e navigator (rodada 13) ----------
  ok(ev('typeof History === "function" && history instanceof History && typeof History.prototype.pushState === "function" && location instanceof Location && navigator instanceof Navigator && screen instanceof Screen && window instanceof Window && document instanceof HTMLDocument'), 'History, Location, Navigator, Screen, Window e HTMLDocument existem e reconhecem os objetos');
  igual(ev(`(function () {
    var r = [], orig = History.prototype.pushState;
    History.prototype.pushState = function (s, t, u) { r.push('remendado:' + u); return orig.apply(this, arguments); };
    history.pushState({ a: 1 }, '', '/nova');
    History.prototype.pushState = orig;
    history.replaceState({ b: 2 }, '', '/outra'); r.push(history.state.b, location.pathname, history.length === 2);
    return r;
  })()`), ['remendado:/nova', 2, '/outra', true], 'quem remenda History.prototype.pushState vale; pushState/replaceState seguem funcionando');
  ok(await espera(ev('navigator.serviceWorker.getRegistrations().then(function (a) { return Array.isArray(a) && a.length === 0; })')) === true, 'navigator.serviceWorker.getRegistrations() devolve lista vazia');
  ok(await espera(ev('navigator.serviceWorker.register("/sw.js").then(function () { return "ok"; }, function (e) { return e.name; })')) === 'SecurityError', 'serviceWorker.register falha com SecurityError');
  ok(await espera(ev('navigator.mediaDevices.enumerateDevices().then(function (a) { return a.length; })')) === 0, 'mediaDevices.enumerateDevices() devolve lista vazia');
  ok(await espera(ev('navigator.mediaDevices.getUserMedia({audio: true}).then(function () { return "ok"; }, function (e) { return e.name; })')) === 'NotAllowedError', 'getUserMedia falha com NotAllowedError');
  ok(ev('navigator.plugins.length === 0 && navigator.javaEnabled() === false && navigator.productSub === "20030107" && navigator.appName === "Netscape"'), 'navigator: plugins, javaEnabled, productSub, appName');
  ok(ev('document.createElementNS("http://www.w3.org/2000/svg", "circle") instanceof SVGCircleElement && !(document.createElement("div") instanceof SVGCircleElement)'), 'SVGCircleElement reconhece só círculos SVG');
  ok(ev('new TextEvent("textInput", {data: "x"}).data === "x" && new GamepadEvent("gamepadconnected") instanceof Event'), 'TextEvent e GamepadEvent');

  // ---------- histórico de verdade ----------
  igual(await rodar(`
    var log = [];
    window.addEventListener('popstate', function (e) { log.push('pop:' + JSON.stringify(e.state) + '@' + location.pathname); });
    window.addEventListener('hashchange', function (e) { log.push('hash:' + e.newURL.split('/').pop()); });
    history.pushState({ n: 1 }, '', '/a?x=1#h'); history.pushState({ n: 2 }, '', '/b');
    var info = [location.pathname + location.search + location.hash, document.URL, history.length, history.state.n, history.state === history.state];
    var erro; try { history.pushState(null, '', 'https://outro.com/x'); } catch (e) { erro = e.name; }
    var estranho; try { history.pushState(function () {}, '', '/c'); } catch (e) { estranho = e.name; }
    history.back(); await new Promise(function (r) { setTimeout(r, 5); });
    history.go(-1); await new Promise(function (r) { setTimeout(r, 5); });
    history.forward(); await new Promise(function (r) { setTimeout(r, 5); });
    location.hash = 'topo'; await new Promise(function (r) { setTimeout(r, 5); });
    history.scrollRestoration = 'manual';
    return [info, erro, estranho, log, location.hash, history.length, history.scrollRestoration, new URL('rel', document.URL).pathname];
  `), [['/b', 'https://site.com/b', 4, 2, true], 'SecurityError', 'DataCloneError', ['pop:{"n":1}@/a', 'pop:{"b":2}@/outra', 'pop:{"n":1}@/a', 'hash:a?x=1#topo'], '#topo', 4, 'manual', '/rel'], 'history: pushState/replaceState/back/forward/go, popstate, hashchange, SecurityError e DataCloneError');

  // ---------- globais da rodada 15: FontFace, onerror, document.fonts, caches ----------
  ok(ev('typeof onerror !== "undefined" && onerror === null && onload === null && typeof onmessage !== "undefined" && window.onpopstate === null && document.onvisibilitychange === null'), 'onerror, onload, onmessage... existem como globais valendo null (bare onerror não dá ReferenceError)');
  igual(await rodar(`
    var f = new FontFace('Minha', 'url(x.woff2)', { weight: '700' });
    var st0 = f.status; var carregou = await f.load();
    document.fonts.add(f);
    var ok2 = [st0, f.status, carregou === f, document.fonts.has(f), document.fonts.size, document.fonts === document.fonts, f.weight, f.family];
    var visto = []; document.fonts.forEach(function (x) { visto.push(x.family); });
    var ready = await document.fonts.ready;
    var semNew; try { FontFace('a', 'b'); } catch (e) { semNew = e.name; }
    document.fonts.delete(f);
    return [ok2, visto, ready === document.fonts, document.fonts.check('16px X'), semNew, document.fonts.size];
  `), [['unloaded', 'loaded', true, true, 1, true, '700', 'Minha'], ['Minha'], true, true, 'TypeError', 0], 'FontFace, document.fonts persistente com add/delete/has/forEach/ready');
  igual(await rodar(`
    var c = await caches.open('v1');
    await c.put('/a', new Response('um'));
    var m = await c.match('/a'), nao = await c.match('/b'), ks = (await c.keys()).length;
    var dentro = [await m.text(), nao === undefined, ks, await caches.has('v1'), (await caches.keys())[0], (await caches.match('/a')) !== undefined];
    var apagou = await c['delete']('/a'), depois = await c.match('/a');
    var gone = await caches['delete']('v1');
    return [dentro, apagou, depois === undefined, gone, await caches.has('v1')];
  `), [['um', true, 1, true, 'v1', true], true, true, true, false], 'caches (Cache Storage) na memória: open/put/match/keys/delete');

  // ---------- captura de exceções: trecho e definição da função ----------
  const c2 = (() => { const v = require('vm'); const cx = v.createContext({}); cx.__parse = h => JSON.stringify(parse(h)); cx.__erro = () => {}; cx.__fim = () => {}; cx.__acordar = () => {}; cx.__aviso = () => {}; cx.__pedir = () => {};
    cx.__pagina = { href: 'https://s.com/', protocolo: 'https:', host: 's.com', agente: 'UA', plataforma: 'iPhone', toque: true, largura: 375, altura: 812, escala: 2, escuro: false, capturar: true };
    for (const f of ['moderno.js', 'ambiente.js', 'extra.js']) v.runInContext(fs.readFileSync(f, 'utf8'), cx); cx.__iniciar(JSON.stringify(parse('<html><body></body></html>'))); return cx; })();
  vm.runInContext(`__fontesAv['https://x/a.js'] = 'linha1\\nvar a = 1;\\nvar q=(function(e){ Object.freeze(e); e.x = 1; })\\nfim';
    var err = new Error('Attempted to assign to readonly property.'); err.line = 3; err.column = 40; err.sourceURL = 'https://x/a.js'; err.stack = '@\\nsort@[native code]\\nrX@\\nDl@';
    __cap(err); var e2 = new Error('Minified React error #460; visit'); e2.stack = 'foo@'; __cap(e2);`, c2);
  const pend2 = vm.runInContext('__pendencias()', c2);
  ok(/readonly property\. @.*a\.js:3:40 => .*e\.x = 1/.test(pend2), 'captura: mostra arquivo:linha:coluna e o trecho do código ao redor do erro');
  ok(/Definição de rX .*não achei nos módulos/.test(pend2) && !/Definição de foo/.test(pend2), 'captura: busca a função do topo da pilha e ignora o ruído do React');

  // ---------- diagnóstico de pendências ----------
  const pend = ev('__pendencias()');
  ok(/React: /.test(pend) && /Pedidos de dados feitos/.test(pend) && /document\.readyState: /.test(pend) && /Pedidos de rede sem resposta: \d+/.test(pend) && /Módulos não concluídos: \d+ de \d+/.test(pend) && /Temporizadores na fila: \d+/.test(pend), '__pendencias lista pedidos, módulos e temporizadores');

  console.log(falhas ? 'FALHAS: ' + falhas : 'TUDO OK');
  process.exit(falhas ? 1 : 0);
})().catch(e => { console.log('FALHOU: exceção', e.stack || e); process.exit(1); });
