// app/Nusky/AmbienteJSExtra.swift
import Foundation

/// Recursos padrão de navegador que o `AmbienteJS` ainda não tinha, para sites modernos abrirem e funcionarem.
/// Roda logo depois do `AmbienteJS`, antes de qualquer script da página.
///
/// O que entra aqui e por quê:
/// - `CSS.supports` respondia sempre "não", e `matchMedia` ignorava orientação e resolução. Sites que conferem
///   recursos antes de abrir (como o claude.ai) concluíam que o navegador estava desatualizado.
/// - `ReadableStream`, `TransformStream`, `MessageChannel`, `customElements`, `TreeWalker`, `crypto.subtle.digest`
///   e outros: apps feitos com Next.js e React usam isso para hidratar a página. Sem eles, a hidratação quebra,
///   a página fica só desenhada e os botões não respondem (era o caso do arena.ai).
/// - `fetch().body` passa a ser um stream, que é como os chats leem a resposta.
extension AmbienteJS {
    static let extra = #"""
// Recursos padrão de navegador que o AmbienteJS ainda não tinha. Roda logo depois dele e antes de qualquer
// script da página. Só define o que falta (ou o que estava errado: CSS.supports e matchMedia).
(function (G) {
  'use strict';
  var nada = function () {};
  var pagina = G.__pagina || {};
  var LARG = pagina.largura || 375, ALT = 667;   // a mesma altura que o motor usa nas consultas de mídia
  function def(o, k, v) { if (o[k] === undefined) { try { Object.defineProperty(o, k, { value: v, writable: true, configurable: true, enumerable: false }); } catch (e) { try { o[k] = v; } catch (e2) {} } } }
  function forca(o, k, v) { try { Object.defineProperty(o, k, { value: v, writable: true, configurable: true, enumerable: false }); } catch (e) { try { o[k] = v; } catch (e2) {} } }
  function erroDom(msg, nome) { return typeof G.DOMException === 'function' ? new G.DOMException(msg, nome) : new Error(msg); }
  function depois(f) { G.setTimeout(f, 0); }

  // ---------- janela ----------
  def(G, 'isSecureContext', true);
  def(G, 'crossOriginIsolated', false);
  def(G, 'origin', G.location ? G.location.origin : '');
  def(G, 'name', ''); def(G, 'status', ''); def(G, 'opener', null); def(G, 'length', 0);
  def(G, 'screenX', 0); def(G, 'screenY', 0);

  // ---------- CSS.supports ----------
  // Responde o que o Safari 15.6 responderia. Antes devolvia sempre false, e qualquer site que confere
  // recursos antes de abrir concluía que o navegador estava desatualizado.
  var CSS_AUSENTE = /container-type|container-name|container\s*:|text-wrap|field-sizing|anchor-name|position-anchor|view-transition|animation-timeline|scroll-timeline|timeline-scope|interpolate-size|color-mix\(|light-dark\(|subgrid|masonry|overscroll-behavior|text-box|:popover-open|:modal|@starting-style|@container|@scope|anchor\(/i;
  function topo(t) {
    var prof = 0, partes = [], ini = 0, op = null;
    for (var i = 0; i < t.length; i++) {
      var ch = t.charAt(i);
      if (ch === '(') prof++; else if (ch === ')') prof--;
      else if (prof === 0 && /\s/.test(ch)) {
        var m = /^\s+(and|or)\s+/i.exec(t.slice(i));
        if (m) { op = op || m[1].toLowerCase(); partes.push(t.slice(ini, i)); i += m[0].length - 1; ini = i + 1; }
      }
    }
    partes.push(t.slice(ini));
    return { op: op, partes: partes };
  }
  function declaracao(d) { return d.indexOf(':') > 0 && !CSS_AUSENTE.test(d); }
  function suporta(c) {
    c = c.trim();
    var n = /^not\s+([\s\S]+)$/i.exec(c);
    if (n) return !suporta(n[1]);
    var t = topo(c);
    if (t.partes.length > 1) {
      var r = t.op !== 'or';
      for (var i = 0; i < t.partes.length; i++) { var v = suporta(t.partes[i]); r = t.op === 'or' ? (r || v) : (r && v); }
      return r;
    }
    var s = /^selector\(([\s\S]*)\)$/i.exec(c);
    if (s) return !CSS_AUSENTE.test(s[1]);
    var g = /^\(([\s\S]*)\)$/.exec(c);
    if (g) {
      var dentro = g[1].trim();
      if (/^not\s/i.test(dentro) || dentro.charAt(0) === '(' || topo(dentro).partes.length > 1) return suporta(dentro);
      return declaracao(dentro);
    }
    return declaracao(c);
  }
  var css = G.CSS || (G.CSS = {});
  css.supports = function (a, b) { return arguments.length >= 2 ? declaracao(String(a) + ':' + String(b)) : suporta(String(a)); };
  if (!css.escape) css.escape = function (s) { return String(s).replace(/[^\w-]/g, '\\$&'); };

  // ---------- matchMedia ----------
  // Mesmas respostas do motor (Rust): em pé, toque, 2x, sem redução de movimento, tema do aparelho.
  function comprimento(v) {
    var m = /^(-?[\d.]+)(px|em|rem|vw|vh)?$/.exec(String(v).trim());
    if (!m) return null;
    var n = parseFloat(m[1]);
    return m[2] === 'em' || m[2] === 'rem' ? n * 16 : m[2] === 'vw' ? n * LARG / 100 : m[2] === 'vh' ? n * ALT / 100 : n;
  }
  function resolucao(v) {
    var m = /^([\d.]+)(dppx|dpi|x)$/.exec(String(v).trim());
    return m ? (m[2] === 'dpi' ? parseFloat(m[1]) / 96 : parseFloat(m[1])) : null;
  }
  function razao(v) {
    var m = /^([\d.]+)\s*\/\s*([\d.]+)$/.exec(String(v).trim());
    return m ? parseFloat(m[1]) / parseFloat(m[2]) : (isNaN(parseFloat(v)) ? null : parseFloat(v));
  }
  function faixa(d) {
    var ops = [], opn = [], atual = '';
    for (var i = 0; i < d.length; i++) {
      var c = d.charAt(i);
      if (c === '<' || c === '>' || c === '=') { var op = c; if (c !== '=' && d.charAt(i + 1) === '=') { op += '='; i++; } opn.push(atual.trim()); ops.push(op); atual = ''; }
      else atual += c;
    }
    opn.push(atual.trim());
    if (!ops.length || ops.length > 2 || opn.length !== ops.length + 1) return false;
    function val(s) { return s === 'width' ? LARG : s === 'height' ? ALT : comprimento(s); }
    for (var k = 0; k < ops.length; k++) {
      var a = val(opn[k]), b = val(opn[k + 1]);
      if (a === null || b === null) return false;
      var ok = ops[k] === '<' ? a < b : ops[k] === '<=' ? a <= b : ops[k] === '>' ? a > b : ops[k] === '>=' ? a >= b : Math.abs(a - b) < 0.01;
      if (!ok) return false;
    }
    return true;
  }
  function condicao(d) {
    d = d.trim().toLowerCase();
    var i = d.indexOf(':');
    if (i > 0 && !/[<>=]/.test(d.slice(0, i))) {
      var n = d.slice(0, i).trim(), v = d.slice(i + 1).trim(), x;
      switch (n) {
        case 'min-width': x = comprimento(v); return x !== null && LARG >= x;
        case 'max-width': x = comprimento(v); return x !== null && LARG <= x;
        case 'width': x = comprimento(v); return x !== null && LARG === x;
        case 'min-height': x = comprimento(v); return x !== null && ALT >= x;
        case 'max-height': x = comprimento(v); return x !== null && ALT <= x;
        case 'height': x = comprimento(v); return x !== null && ALT === x;
        case 'orientation': return v === 'portrait';
        case 'hover': case 'any-hover': return v === 'none';
        case 'pointer': case 'any-pointer': return v === 'coarse';
        case 'prefers-color-scheme': return (v === 'dark') === !!pagina.escuro;
        case 'prefers-reduced-motion': case 'prefers-contrast': case 'prefers-reduced-transparency': return v === 'no-preference';
        case 'forced-colors': case 'inverted-colors': return v === 'none';
        case 'display-mode': return v === 'browser';
        case 'update': return v === 'fast';
        case 'scripting': return v === 'enabled';
        case 'min-resolution': x = resolucao(v); return x !== null && 2 >= x;
        case 'max-resolution': x = resolucao(v); return x !== null && 2 <= x;
        case '-webkit-min-device-pixel-ratio': return 2 >= parseFloat(v);
        case '-webkit-max-device-pixel-ratio': return 2 <= parseFloat(v);
        case 'min-aspect-ratio': x = razao(v); return x !== null && LARG / ALT >= x;
        case 'max-aspect-ratio': x = razao(v); return x !== null && LARG / ALT <= x;
        case 'aspect-ratio': x = razao(v); return x !== null && Math.abs(LARG / ALT - x) < 0.01;
        case 'min-color': case 'color': return true;
        default: return false;
      }
    }
    if (d === 'color' || d === 'pointer' || d === 'any-pointer') return true;
    if (d === 'hover' || d === 'any-hover') return false;
    return faixa(d);
  }
  function consulta(q) {
    var neg = false;
    q = q.trim().toLowerCase();
    if (/^not\s/.test(q)) { neg = true; q = q.slice(4).trim(); }
    q = q.replace(/^only\s+/, '');
    if (q === '') return !neg;
    var ok = true, partes = q.split(/\s+and\s+/);
    for (var i = 0; i < partes.length; i++) {
      var p = partes[i].trim(), m = /^\(([\s\S]*)\)$/.exec(p);
      if (m) ok = ok && condicao(m[1]);
      else if (p !== 'screen' && p !== 'all') ok = false;
    }
    return neg ? !ok : ok;
  }
  function avaliaMedia(q) {
    var r = false, prof = 0, ini = 0;
    q = String(q);
    for (var i = 0; i <= q.length; i++) {
      var c = q.charAt(i);
      if (c === '(') prof++; else if (c === ')') prof--;
      else if ((c === ',' && prof === 0) || i === q.length) { if (consulta(q.slice(ini, i))) r = true; ini = i + 1; }
    }
    return r;
  }
  function MediaQueryList(q) {
    this.media = q; this.matches = avaliaMedia(q); this.onchange = null;
  }
  MediaQueryList.prototype.addListener = nada; MediaQueryList.prototype.removeListener = nada;
  MediaQueryList.prototype.addEventListener = nada; MediaQueryList.prototype.removeEventListener = nada;
  MediaQueryList.prototype.dispatchEvent = function () { return true; };
  forca(G, 'MediaQueryList', MediaQueryList);
  forca(G, 'matchMedia', function (q) { return new MediaQueryList(String(q)); });

  // ---------- classes que só existem para "instanceof" ----------
  function forma(nome, teste) {
    var F = function () { throw new TypeError('Illegal constructor'); };
    try { Object.defineProperty(F, 'name', { value: nome }); } catch (e) {}
    Object.defineProperty(F, Symbol.hasInstance, { value: teste });
    def(G, nome, F);
  }
  forma('NodeList', function (v) { return Array.isArray(v); });
  forma('HTMLCollection', function (v) { return Array.isArray(v); });
  forma('DOMTokenList', function (v) { return !!v && typeof v.contains === 'function' && typeof v.toggle === 'function'; });
  forma('CSSStyleDeclaration', function (v) { return !!v && typeof v.getPropertyValue === 'function'; });
  forma('Selection', function (v) { return !!v && typeof v.removeAllRanges === 'function'; });
  if (typeof G.Range !== 'function') {
    var Range = function Range() { return G.document.createRange(); };
    Object.defineProperty(Range, Symbol.hasInstance, { value: function (v) { return !!v && typeof v.setStart === 'function' && typeof v.selectNodeContents === 'function'; } });
    def(G, 'Range', Range);
  }

  // ---------- eventos ----------
  function sub(nome, base, extra) {
    var C = function (tipo, init) {
      base.call(this, tipo, init); init = init || {};
      for (var k in extra) if (this[k] === undefined || init[k] !== undefined) this[k] = init[k] === undefined ? extra[k] : init[k];
    };
    C.prototype = Object.create(base.prototype); C.prototype.constructor = C;
    try { Object.defineProperty(C, 'name', { value: nome }); } catch (e) {}
    return C;
  }
  def(G, 'UIEvent', sub('UIEvent', G.Event, { detail: 0, view: null }));
  def(G, 'WheelEvent', sub('WheelEvent', G.MouseEvent || G.Event, { deltaX: 0, deltaY: 0, deltaZ: 0, deltaMode: 0 }));
  def(G, 'PromiseRejectionEvent', sub('PromiseRejectionEvent', G.Event, { promise: undefined, reason: undefined }));
  function msgEvento(d) {
    var e = typeof G.MessageEvent === 'function' ? new G.MessageEvent('message', { data: d }) : new G.Event('message');
    if (e.data === undefined) e.data = d;
    return e;
  }

  // ---------- geometria ----------
  function DOMRectReadOnly(x, y, w, h) { this.x = +x || 0; this.y = +y || 0; this.width = +w || 0; this.height = +h || 0; }
  Object.defineProperties(DOMRectReadOnly.prototype, {
    top: { get: function () { return Math.min(this.y, this.y + this.height); } },
    left: { get: function () { return Math.min(this.x, this.x + this.width); } },
    right: { get: function () { return Math.max(this.x, this.x + this.width); } },
    bottom: { get: function () { return Math.max(this.y, this.y + this.height); } }
  });
  DOMRectReadOnly.prototype.toJSON = function () { return { x: this.x, y: this.y, width: this.width, height: this.height, top: this.top, right: this.right, bottom: this.bottom, left: this.left }; };
  DOMRectReadOnly.fromRect = function (o) { o = o || {}; return new DOMRectReadOnly(o.x, o.y, o.width, o.height); };
  function DOMRect(x, y, w, h) { DOMRectReadOnly.call(this, x, y, w, h); }
  DOMRect.prototype = Object.create(DOMRectReadOnly.prototype); DOMRect.prototype.constructor = DOMRect;
  DOMRect.fromRect = function (o) { o = o || {}; return new DOMRect(o.x, o.y, o.width, o.height); };
  def(G, 'DOMRectReadOnly', DOMRectReadOnly); def(G, 'DOMRect', DOMRect);

  // ---------- percorrer a árvore ----------
  var NF = { FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3, SHOW_ALL: 0xFFFFFFFF, SHOW_ELEMENT: 1, SHOW_ATTRIBUTE: 2, SHOW_TEXT: 4, SHOW_CDATA_SECTION: 8,
    SHOW_PROCESSING_INSTRUCTION: 64, SHOW_COMMENT: 128, SHOW_DOCUMENT: 256, SHOW_DOCUMENT_TYPE: 512, SHOW_DOCUMENT_FRAGMENT: 1024 };
  def(G, 'NodeFilter', NF);
  function aceita(tw, n) {
    if (!(tw.whatToShow & (1 << (n.nodeType - 1)))) return 3;
    var f = tw.filter;
    if (!f) return 1;
    return typeof f === 'function' ? f(n) : f.acceptNode(n);
  }
  function seguinte(raiz, n, entrar) {
    if (entrar && n.childNodes && n.childNodes.length) return n.childNodes[0];
    while (n && n !== raiz) { var ir = n.nextSibling; if (ir) return ir; n = n.parentNode; }
    return null;
  }
  function todos(raiz) { var r = [], n = raiz; while ((n = seguinte(raiz, n, true))) r.push(n); return r; }
  function TreeWalker(raiz, mostrar, filtro) { this.root = raiz; this.whatToShow = mostrar === undefined ? 0xFFFFFFFF : mostrar >>> 0; this.filter = filtro || null; this.currentNode = raiz; }
  TreeWalker.prototype.nextNode = function () {
    var n = this.currentNode, entrar = true;
    for (;;) {
      n = seguinte(this.root, n, entrar);
      if (!n) return null;
      var r = aceita(this, n);
      if (r === 1) { this.currentNode = n; return n; }
      entrar = r !== 2;
    }
  };
  TreeWalker.prototype.previousNode = function () {
    var lista = todos(this.root); lista.unshift(this.root);
    for (var i = lista.indexOf(this.currentNode) - 1; i >= 0; i--) if (lista[i] !== this.root && aceita(this, lista[i]) === 1) { this.currentNode = lista[i]; return lista[i]; }
    return null;
  };
  TreeWalker.prototype.parentNode = function () {
    for (var p = this.currentNode.parentNode; p && p !== this.root.parentNode; p = p.parentNode) { if (p !== this.root && aceita(this, p) === 1) { this.currentNode = p; return p; } if (p === this.root) break; }
    return null;
  };
  TreeWalker.prototype.firstChild = function () { var c = this.currentNode.childNodes || []; for (var i = 0; i < c.length; i++) if (aceita(this, c[i]) === 1) { this.currentNode = c[i]; return c[i]; } return null; };
  TreeWalker.prototype.lastChild = function () { var c = this.currentNode.childNodes || []; for (var i = c.length - 1; i >= 0; i--) if (aceita(this, c[i]) === 1) { this.currentNode = c[i]; return c[i]; } return null; };
  TreeWalker.prototype.nextSibling = function () { for (var n = this.currentNode.nextSibling; n; n = n.nextSibling) if (aceita(this, n) === 1) { this.currentNode = n; return n; } return null; };
  TreeWalker.prototype.previousSibling = function () { for (var n = this.currentNode.previousSibling; n; n = n.previousSibling) if (aceita(this, n) === 1) { this.currentNode = n; return n; } return null; };
  def(G, 'TreeWalker', TreeWalker);
  if (G.Document && G.Document.prototype) {
    G.Document.prototype.createTreeWalker = function (r, m, f) { return new TreeWalker(r, m, f); };
    G.Document.prototype.createNodeIterator = function (r, m, f) {
      var tw = new TreeWalker(r, m, f);
      return { root: r, whatToShow: tw.whatToShow, filter: tw.filter, referenceNode: r, nextNode: function () { var n = tw.nextNode(); if (n) this.referenceNode = n; return n; }, previousNode: function () { var n = tw.previousNode(); if (n) this.referenceNode = n; return n; }, detach: nada };
    };
  }

  // ---------- mensagens ----------
  function MessagePort() { this.onmessage = null; this.onmessageerror = null; this.__outra = null; this.__ouvintes = []; this.__fechada = false; }
  MessagePort.prototype.postMessage = function (d) {
    var alvo = this.__outra;
    if (!alvo || this.__fechada) return;
    depois(function () {
      if (alvo.__fechada) return;
      var e = msgEvento(d);
      if (typeof alvo.onmessage === 'function') alvo.onmessage(e);
      alvo.__ouvintes.slice().forEach(function (f) { f.call(alvo, e); });
    });
  };
  MessagePort.prototype.addEventListener = function (t, f) { if (t === 'message' && typeof f === 'function' && this.__ouvintes.indexOf(f) < 0) this.__ouvintes.push(f); };
  MessagePort.prototype.removeEventListener = function (t, f) { var i = this.__ouvintes.indexOf(f); if (i >= 0) this.__ouvintes.splice(i, 1); };
  MessagePort.prototype.start = nada;
  MessagePort.prototype.close = function () { this.__fechada = true; };
  function MessageChannel() { this.port1 = new MessagePort(); this.port2 = new MessagePort(); this.port1.__outra = this.port2; this.port2.__outra = this.port1; }
  def(G, 'MessagePort', MessagePort); def(G, 'MessageChannel', MessageChannel);

  var canais = Object.create(null);
  function BroadcastChannel(nome) { this.name = String(nome); this.onmessage = null; this.__ouvintes = []; this.__fechado = false; (canais[this.name] = canais[this.name] || []).push(this); }
  BroadcastChannel.prototype.postMessage = function (d) {
    var self = this;
    (canais[this.name] || []).forEach(function (c) {
      if (c === self || c.__fechado) return;
      depois(function () { var e = msgEvento(d); if (typeof c.onmessage === 'function') c.onmessage(e); c.__ouvintes.slice().forEach(function (f) { f.call(c, e); }); });
    });
  };
  BroadcastChannel.prototype.addEventListener = MessagePort.prototype.addEventListener;
  BroadcastChannel.prototype.removeEventListener = MessagePort.prototype.removeEventListener;
  BroadcastChannel.prototype.close = function () { this.__fechado = true; var l = canais[this.name] || [], i = l.indexOf(this); if (i >= 0) l.splice(i, 1); };
  def(G, 'BroadcastChannel', BroadcastChannel);

  // ---------- elementos personalizados ----------
  // Antes, `define` só guardava o nome: nenhum elemento era criado, ligado ou atualizado, e sites feitos com
  // componentes (YouTube, Polymer, Lit, GitHub) ficavam vazios. Agora há ciclo de vida de verdade: construtor,
  // attributeChangedCallback, connectedCallback e disconnectedCallback, no upgrade de elementos que já estavam na
  // página e nos criados depois. Os ganchos só são instalados no primeiro `define`: página sem componentes não paga nada.
  var registro = Object.create(null), espera = Object.create(null), defs = Object.create(null), porCtor = [];
  var ganchos = false, alvoUpgrade = null, lote = false;
  var Elem = G.Element, NodeP = G.Node.prototype, ElemP = Elem.prototype;
  function relatar(e) { try { if (typeof G.__erro === 'function') G.__erro('elemento personalizado: ' + (e && e.message ? e.message : e)); } catch (x) {} }
  function defDoCtor(c) { for (var i = 0; i < porCtor.length; i++) if (porCtor[i].C === c) return porCtor[i]; return null; }
  function chamar(el, nome, args) { var f = el[nome]; if (typeof f === 'function') { try { f.apply(el, args); } catch (e) { relatar(e); } } }
  function percorrer(no, fn) {
    if (no.nodeType === 1) fn(no);
    var cs = no.childNodes.slice();
    for (var i = 0; i < cs.length; i++) percorrer(cs[i], fn);
    if (no.__sombra) percorrer(no.__sombra, fn);
  }
  function HTMLElementCE() {
    var c = new.target, d = c ? defDoCtor(c) : null;
    if (!d) throw new TypeError('Illegal constructor');
    var el;
    if (alvoUpgrade) { el = alvoUpgrade; alvoUpgrade = null; }
    else { el = new Elem(d.nome); el.__ran = false; el.__ce = 2; el.__def = d; }
    Object.setPrototypeOf(el, c.prototype);
    return el;
  }
  HTMLElementCE.prototype = ElemP;
  // A classe base vale desde já: `class X extends HTMLElement` costuma ser escrita antes do `define`.
  forca(G, 'HTMLElement', HTMLElementCE);
  function elevar(el, d) {
    if (el.__ce) return;
    el.__ce = 1; el.__def = d; alvoUpgrade = el;
    try { new d.C(); } catch (e) { relatar(e); }
    alvoUpgrade = null; el.__ce = 2;
    if (d.attr) for (var i = 0; i < el.__attrs.length; i++) { var a = el.__attrs[i]; if (d.obs[a[0]]) chamar(el, 'attributeChangedCallback', [a[0], null, a[1]]); }
    if (el.isConnected && !el.__conectado) { el.__conectado = true; chamar(el, 'connectedCallback', []); }
  }
  function conectar(raiz) {
    percorrer(raiz, function (el) {
      var d = defs[el.localName];
      if (!d) return;
      if (!el.__ce) { elevar(el, d); return; }
      if (el.__ce === 2 && !el.__conectado) { el.__conectado = true; chamar(el, 'connectedCallback', []); }
    });
  }
  function desconectar(raiz) {
    percorrer(raiz, function (el) { if (el.__ce === 2 && el.__conectado) { el.__conectado = false; chamar(el, 'disconnectedCallback', []); } });
  }
  function instalarGanchos() {
    if (ganchos) return; ganchos = true;
    var oIns = NodeP.insertBefore, oAnex = NodeP.__anexar, oRem = NodeP.removeChild, oLimpar = NodeP.__limpar;
    NodeP.insertBefore = function (n) { var r = oIns.apply(this, arguments); if (n && n.nodeType === 1 && this.isConnected) conectar(n); return r; };
    NodeP.__anexar = function (n) { var r = oAnex.apply(this, arguments); if (n && n.nodeType === 1 && this.isConnected) conectar(n); return r; };
    NodeP.removeChild = function (n) { var estava = this.isConnected, r = oRem.apply(this, arguments); if (estava && n && n.nodeType === 1) desconectar(n); return r; };
    NodeP.__limpar = function () { var removidos = this.isConnected ? this.childNodes.slice() : null; var r = oLimpar.apply(this, arguments); if (removidos) removidos.forEach(function (n) { if (n.nodeType === 1) desconectar(n); }); return r; };
    var oDef = ElemP.__definirAttr, oRemAttr = ElemP.removeAttribute;
    ElemP.__definirAttr = function (n) {
      var d = this.__ce === 2 ? this.__def : null;
      if (!d || !d.attr || !d.obs[n]) return oDef.apply(this, arguments);
      var velho = this.getAttribute(n), r = oDef.apply(this, arguments), novo = this.getAttribute(n);
      if (velho !== novo) chamar(this, 'attributeChangedCallback', [n, velho, novo]);
      return r;
    };
    ElemP.removeAttribute = function (n) {
      var nome = String(n).toLowerCase(), d = this.__ce === 2 ? this.__def : null;
      var velho = d && d.attr && d.obs[nome] ? this.getAttribute(nome) : null;
      var r = oRemAttr.apply(this, arguments);
      if (velho !== null) chamar(this, 'attributeChangedCallback', [nome, velho, null]);
      return r;
    };
    var DP = Object.getPrototypeOf(G.document), oCria = DP.createElement;
    DP.createElement = function (t) {
      var d = defs[String(t).toLowerCase()];
      if (d) { try { return new d.C(); } catch (e) { relatar(e); } }
      return oCria.apply(this, arguments);
    };
  }
  function elevarTudo() {
    lote = false;
    percorrer(G.document, function (el) { var d = defs[el.localName]; if (d && !el.__ce) elevar(el, d); });
  }
  var CE = {
    define: function (n, C) {
      n = String(n).toLowerCase();
      if (typeof C !== 'function') throw new TypeError('The referenced constructor is not a constructor');
      if (n.indexOf('-') < 1 || !/^[a-z][a-z0-9._\u00b7-]*$/.test(n)) throw erroDom('"' + n + '" is not a valid custom element name', 'SyntaxError');
      if (registro[n]) throw erroDom('The name "' + n + '" has already been used with this registry', 'NotSupportedError');
      if (defDoCtor(C)) throw erroDom('This constructor has already been used with this registry', 'NotSupportedError');
      var obs = Object.create(null), lista = [];
      try { if (C.observedAttributes) lista = Array.prototype.slice.call(C.observedAttributes); } catch (e) { relatar(e); }
      lista.forEach(function (a) { obs[String(a).toLowerCase()] = true; });
      var d = { nome: n, C: C, obs: obs, attr: lista.length > 0 };
      registro[n] = C; defs[n] = d; porCtor.push(d);
      instalarGanchos();
      // vários define seguidos viram uma varredura só do documento
      if (!lote) { lote = true; Promise.resolve().then(elevarTudo); }
      var w = espera[n]; espera[n] = null;
      if (w) Promise.resolve().then(function () { w.forEach(function (f) { f(C); }); });
    },
    get: function (n) { return registro[String(n).toLowerCase()]; },
    getName: function (C) { var d = defDoCtor(C); return d ? d.nome : null; },
    whenDefined: function (n) { n = String(n).toLowerCase(); return registro[n] ? Promise.resolve(registro[n]) : new Promise(function (ok) { (espera[n] = espera[n] || []).push(ok); }); },
    upgrade: function (raiz) { if (!raiz) return; percorrer(raiz, function (el) { var d = defs[el.localName]; if (d && !el.__ce) elevar(el, d); }); }
  };
  forca(G, 'customElements', CE);
  forca(G, 'CustomElementRegistry', function CustomElementRegistry() {});
  if (!ElemP.attachInternals) ElemP.attachInternals = function () {
    return { setFormValue: nada, setValidity: nada, checkValidity: function () { return true; }, reportValidity: function () { return true; }, states: new Set(), form: null, labels: [], validity: { valid: true }, shadowRoot: this.shadowRoot || null };
  };

  // ShadowRoot tem innerHTML; DocumentFragment (que é o que usamos como raiz de sombra) não tinha.
  if (!Object.getOwnPropertyDescriptor(G.DocumentFragment.prototype, 'innerHTML')) Object.defineProperty(G.DocumentFragment.prototype, 'innerHTML', {
    configurable: true,
    get: function () {
      var o = [];
      this.childNodes.forEach(function (n) { o.push(n.nodeType === 1 ? n.outerHTML : n.nodeType === 8 ? '<!--' + n.data + '-->' : String(n.data).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')); });
      return o.join('');
    },
    set: function (h) {
      var t = G.document.createElement('div'); t.innerHTML = h == null ? '' : String(h);
      var filhos = t.childNodes.slice(); t.__limpar(); this.__limpar();
      for (var i = 0; i < filhos.length; i++) this.__anexar(filhos[i]);
    }
  });

  // Interfaces HTML*Element de verdade: antes só havia 18, todas apelidos de HTMLElement (então `div instanceof HTMLLIElement`
  // dava true), e as demais nem existiam: o GitHub falhava com "Can't find variable: HTMLMetaElement" e "HTMLLIElement".
  // Cada uma agora confere a tag no instanceof; o prototype continua sendo o de Element (o que o resto do ambiente espera).
  (function () {
    var TAGS = { Anchor: ['a'], Area: ['area'], Audio: ['audio'], BR: ['br'], Base: ['base'], Body: ['body'], Button: ['button'], Canvas: ['canvas'],
      DList: ['dl'], Data: ['data'], DataList: ['datalist'], Details: ['details'], Dialog: ['dialog'], Div: ['div'], Embed: ['embed'], FieldSet: ['fieldset'],
      Font: ['font'], Form: ['form'], HR: ['hr'], Head: ['head'], Heading: ['h1', 'h2', 'h3', 'h4', 'h5', 'h6'], Html: ['html'], IFrame: ['iframe'], Image: ['img'],
      Input: ['input'], LI: ['li'], Label: ['label'], Legend: ['legend'], Link: ['link'], Map: ['map'], Media: ['audio', 'video'], Menu: ['menu'], Meta: ['meta'],
      Meter: ['meter'], Mod: ['ins', 'del'], OList: ['ol'], Object: ['object'], OptGroup: ['optgroup'], Option: ['option'], Output: ['output'], Paragraph: ['p'],
      Param: ['param'], Picture: ['picture'], Pre: ['pre'], Progress: ['progress'], Quote: ['q', 'blockquote'], Script: ['script'], Select: ['select'], Slot: ['slot'],
      Source: ['source'], Span: ['span'], Style: ['style'], TableCaption: ['caption'], TableCell: ['td', 'th'], TableCol: ['col', 'colgroup'], Table: ['table'],
      TableRow: ['tr'], TableSection: ['thead', 'tbody', 'tfoot'], Template: ['template'], TextArea: ['textarea'], Time: ['time'], Title: ['title'], Track: ['track'],
      UList: ['ul'], Video: ['video'] };
    Object.keys(TAGS).forEach(function (n) {
      var tags = TAGS[n], F = function () { throw new TypeError('Illegal constructor'); };
      F.prototype = ElemP;
      Object.defineProperty(F, Symbol.hasInstance, { value: function (v) { return !!v && v.nodeType === 1 && tags.indexOf(v.localName) >= 0; } });
      forca(G, 'HTML' + n + 'Element', F);
    });
    if (typeof G.HTMLUnknownElement === 'undefined') forca(G, 'HTMLUnknownElement', HTMLElementCE);
  })();

  // ---------- folhas de estilo (CSSStyleSheet, <style>.sheet, adoptedStyleSheets) ----------
  // Bibliotecas de CSS-em-JS gravam as regras com sheet.insertRule() e deixam o <style> vazio. Antes o insertRule
  // não fazia nada, então esses sites perdiam todo o estilo. Agora o texto das regras vai para a página.
  function separarRegras(texto) {
    var regras = [], prof = 0, ini = 0, asp = 0;
    for (var i = 0; i < texto.length; i++) {
      var c = texto.charAt(i);
      if (asp) { if (c === '\\') i++; else if (c === asp) asp = 0; continue; }
      if (c === '"' || c === "'") { asp = c; continue; }
      if (c === '/' && texto.charAt(i + 1) === '*') { var f = texto.indexOf('*/', i + 2); i = f < 0 ? texto.length : f + 1; continue; }
      if (c === '{') prof++;
      else if (c === '}') { prof--; if (prof === 0) { regras.push(texto.slice(ini, i + 1).trim()); ini = i + 1; } }
      else if (c === ';' && prof === 0) { regras.push(texto.slice(ini, i + 1).trim()); ini = i + 1; }
    }
    var resto = texto.slice(ini).trim(); if (resto) regras.push(resto);
    return regras.filter(Boolean).map(regraObj);
  }
  function regraObj(t) {
    var m = /^([^{]*)\{/.exec(t);
    return { cssText: t, selectorText: m ? m[1].trim() : '', type: t.charAt(0) === '@' ? 4 : 1, style: { cssText: m ? t.slice(m[0].length, t.lastIndexOf('}')) : '' } };
  }
  function FolhaCSS(opts) { this.cssRules = []; this.__t = ''; this.__dono = null; this.disabled = false; this.media = { mediaText: (opts && opts.media) || '' }; }
  FolhaCSS.prototype.__sync = function () {
    this.__t = this.cssRules.map(function (r) { return r.cssText; }).join('\n');
    if (this.__dono) { this.__dono.__folha = this; if (typeof G.__sujar === 'function') G.__sujar(); }
  };
  FolhaCSS.prototype.insertRule = function (regra, i) {
    var idx = i === undefined ? 0 : (i | 0);
    if (idx < 0 || idx > this.cssRules.length) throw erroDom('Failed to execute \'insertRule\' on \'CSSStyleSheet\': The index provided is larger than the maximum index.', 'IndexSizeError');
    this.cssRules.splice(idx, 0, regraObj(String(regra))); this.__sync(); return idx;
  };
  FolhaCSS.prototype.deleteRule = function (i) { if (i >= 0 && i < this.cssRules.length) { this.cssRules.splice(i, 1); this.__sync(); } };
  FolhaCSS.prototype.removeRule = FolhaCSS.prototype.deleteRule;
  FolhaCSS.prototype.addRule = function (sel, estilo, i) { return this.insertRule(sel + '{' + estilo + '}', i === undefined ? this.cssRules.length : i); };
  FolhaCSS.prototype.replaceSync = function (t) { this.cssRules = separarRegras(String(t)); this.__sync(); };
  FolhaCSS.prototype.replace = function (t) { this.replaceSync(t); return Promise.resolve(this); };
  Object.defineProperty(FolhaCSS.prototype, 'rules', { get: function () { return this.cssRules; } });
  forca(G, 'CSSStyleSheet', FolhaCSS);
  if (!Object.getOwnPropertyDescriptor(ElemP, 'sheet')) Object.defineProperty(ElemP, 'sheet', {
    configurable: true,
    get: function () {
      if (this.localName !== 'style') return null;
      if (!this.__folhaObj) { var f = this.__folhaObj = new FolhaCSS(); f.__dono = this; f.cssRules = separarRegras(this.textContent); }
      return this.__folhaObj;
    }
  });
  function adotar(alvo, lista, ondeEstilos, primeiro) {
    var antigas = alvo.__adotadas || [];
    antigas.forEach(function (f) { if (lista.indexOf(f) < 0 && f.__dono && f.__dono.parentNode) { f.__dono.parentNode.removeChild(f.__dono); f.__dono = null; } });
    lista.forEach(function (f) {
      if (!f || typeof f !== 'object' || !('cssRules' in f)) return;
      if (!f.__dono) { var st = G.document.createElement('style'); f.__dono = st; f.__sync(); st.__ran = true; if (primeiro) ondeEstilos.insertBefore(st, ondeEstilos.firstChild); else ondeEstilos.appendChild(st); }
    });
    alvo.__adotadas = lista.slice();
  }
  Object.defineProperty(G.DocumentFragment.prototype, 'adoptedStyleSheets', {
    configurable: true, get: function () { return this.__adotadas || []; },
    set: function (v) { adotar(this, Array.prototype.slice.call(v || []), this, true); }
  });
  var DocP = Object.getPrototypeOf(G.document);
  Object.defineProperty(DocP, 'adoptedStyleSheets', {
    configurable: true, get: function () { return this.__adotadas || []; },
    set: function (v) { adotar(this, Array.prototype.slice.call(v || []), this.head || this.documentElement, false); }
  });
  Object.defineProperty(DocP, 'styleSheets', {
    configurable: true,
    get: function () { var r = [], self = this; (function v(n) { for (var i = 0; i < n.childNodes.length; i++) { var f = n.childNodes[i]; if (f.nodeType !== 1) continue; if (f.localName === 'style') r.push(f.sheet); else v(f); } })(self); return r; }
  });

  // ---------- streams ----------
  function ReadableStream(src, estr) {
    var self = this;
    src = src || {};
    this.__fila = []; this.__esperas = []; this.__estado = 'readable'; this.__erro = undefined; this.__trava = null;
    this.__puxando = false; this.__outraVez = false; this.__pronto = false; this.__src = src;
    this.__hwm = estr && estr.highWaterMark !== undefined ? estr.highWaterMark : 1;
    this.__ctl = {
      enqueue: function (c) {
        if (self.__estado !== 'readable') throw new TypeError('Cannot enqueue a chunk into a closed or errored stream');
        if (self.__esperas.length) self.__esperas.shift().ok({ value: c, done: false }); else self.__fila.push(c);
        self.__puxar();
      },
      close: function () { if (self.__estado !== 'readable') return; self.__estado = 'closed'; if (!self.__fila.length) self.__encerrar(); },
      error: function (e) { self.__falhar(e); }
    };
    Object.defineProperty(this.__ctl, 'desiredSize', { get: function () { return self.__estado === 'readable' ? self.__hwm - self.__fila.length : (self.__estado === 'closed' ? 0 : null); } });
    var ini;
    try { ini = src.start ? src.start(this.__ctl) : undefined; } catch (e) { this.__falhar(e); ini = undefined; }
    Promise.resolve(ini).then(function () { self.__pronto = true; self.__puxar(); }, function (e) { self.__falhar(e); });
  }
  ReadableStream.prototype.__encerrar = function () {
    this.__esperas.splice(0).forEach(function (w) { w.ok({ value: undefined, done: true }); });
    if (this.__fechadoOk) this.__fechadoOk();
  };
  ReadableStream.prototype.__falhar = function (e) {
    if (this.__estado === 'errored') return;
    this.__estado = 'errored'; this.__erro = e === undefined ? new TypeError('stream error') : e; this.__fila = [];
    this.__esperas.splice(0).forEach(function (w) { w.no(e); });
    if (this.__fechadoNo) this.__fechadoNo(this.__erro);
  };
  ReadableStream.prototype.__puxar = function () {
    var self = this;
    if (!self.__pronto || self.__estado !== 'readable' || !self.__src.pull) return;
    if (!(self.__esperas.length || self.__fila.length < self.__hwm)) return;
    if (self.__puxando) { self.__outraVez = true; return; }
    self.__puxando = true;
    var r;
    try { r = self.__src.pull(self.__ctl); } catch (e) { self.__puxando = false; self.__falhar(e); return; }
    Promise.resolve(r).then(function () {
      self.__puxando = false;
      if (self.__outraVez) { self.__outraVez = false; self.__puxar(); }
    }, function (e) { self.__puxando = false; self.__falhar(e); });
  };
  ReadableStream.prototype.__ler = function () {
    var self = this;
    if (self.__fila.length) {
      var v = self.__fila.shift();
      if (self.__estado === 'closed' && !self.__fila.length) self.__encerrar(); else self.__puxar();
      return Promise.resolve({ value: v, done: false });
    }
    if (self.__estado === 'closed') return Promise.resolve({ value: undefined, done: true });
    if (self.__estado === 'errored') return Promise.reject(self.__erro);
    return new Promise(function (ok, no) { self.__esperas.push({ ok: ok, no: no }); self.__puxar(); });
  };
  Object.defineProperty(ReadableStream.prototype, 'locked', { get: function () { return !!this.__trava; } });
  ReadableStream.prototype.getReader = function () {
    var s = this;
    if (s.__trava) throw new TypeError('ReadableStream is locked');
    var fechado = new Promise(function (ok, no) { s.__fechadoOk = ok; s.__fechadoNo = no; });
    fechado.then(nada, nada);
    if (s.__estado === 'closed' && !s.__fila.length) s.__fechadoOk();
    if (s.__estado === 'errored') s.__fechadoNo(s.__erro);
    var leitor = {
      closed: fechado,
      read: function () { return s.__ler(); },
      cancel: function (m) { return s.cancel(m); },
      releaseLock: function () { if (s.__trava === leitor) s.__trava = null; }
    };
    s.__trava = leitor;
    return leitor;
  };
  ReadableStream.prototype.cancel = function (m) {
    var s = this;
    if (s.__estado === 'errored') return Promise.reject(s.__erro);
    s.__estado = 'closed'; s.__fila = []; s.__encerrar();
    return Promise.resolve(s.__src.cancel ? s.__src.cancel(m) : undefined).then(function () {});
  };
  ReadableStream.prototype.tee = function () {
    var r = this.getReader(), c1, c2;
    var a = new ReadableStream({ start: function (c) { c1 = c; } }), b = new ReadableStream({ start: function (c) { c2 = c; } });
    (function bomba() {
      r.read().then(function (x) {
        if (x.done) { c1.close(); c2.close(); return; }
        c1.enqueue(x.value); c2.enqueue(x.value); bomba();
      }, function (e) { c1.error(e); c2.error(e); });
    })();
    return [a, b];
  };
  ReadableStream.prototype.pipeTo = function (dest) {
    var w = dest.getWriter(), r = this.getReader();
    return new Promise(function (ok, no) {
      (function passo() {
        r.read().then(function (x) {
          if (x.done) { w.close().then(function () { w.releaseLock(); ok(); }, no); return; }
          w.write(x.value).then(passo, no);
        }, no);
      })();
    });
  };
  ReadableStream.prototype.pipeThrough = function (t) { this.pipeTo(t.writable).then(nada, nada); return t.readable; };
  ReadableStream.prototype[Symbol.asyncIterator] = ReadableStream.prototype.values = function () {
    var r = this.getReader();
    return {
      next: function () { return r.read(); },
      'return': function () { r.releaseLock(); return Promise.resolve({ value: undefined, done: true }); },
      [Symbol.asyncIterator]: function () { return this; }
    };
  };
  ReadableStream.from = function (it) {
    var iter = it[Symbol.asyncIterator] ? it[Symbol.asyncIterator]() : it[Symbol.iterator]();
    return new ReadableStream({ pull: function (c) { return Promise.resolve(iter.next()).then(function (x) { if (x.done) c.close(); else c.enqueue(x.value); }); } });
  };

  function WritableStream(sink) {
    var self = this;
    this.__sink = sink || {}; this.__trava = false; this.__estado = 'writable';
    this.__ctl = { error: function (e) { self.__estado = 'errored'; self.__erroValor = e; }, signal: { aborted: false } };
    this.__cadeia = Promise.resolve().then(function () { return self.__sink.start ? self.__sink.start(self.__ctl) : undefined; });
  }
  Object.defineProperty(WritableStream.prototype, 'locked', { get: function () { return this.__trava; } });
  WritableStream.prototype.getWriter = function () {
    var s = this;
    if (s.__trava) throw new TypeError('WritableStream is locked');
    s.__trava = true;
    var fechado = new Promise(function (ok, no) { s.__ok = ok; s.__no = no; });
    fechado.then(nada, nada);
    var w = {
      ready: Promise.resolve(), desiredSize: 1, closed: fechado,
      write: function (c) { s.__cadeia = s.__cadeia.then(function () { return s.__sink.write ? s.__sink.write(c, s.__ctl) : undefined; }); return s.__cadeia; },
      close: function () { s.__cadeia = s.__cadeia.then(function () { return s.__sink.close ? s.__sink.close() : undefined; }).then(function () { s.__estado = 'closed'; s.__ok(); }); return s.__cadeia; },
      abort: function (m) { s.__estado = 'errored'; s.__no(m); return Promise.resolve(s.__sink.abort ? s.__sink.abort(m) : undefined); },
      releaseLock: function () { s.__trava = false; }
    };
    return w;
  };
  WritableStream.prototype.close = function () { var w = this.getWriter(); return w.close(); };
  WritableStream.prototype.abort = function (m) { this.__estado = 'errored'; return Promise.resolve(this.__sink.abort ? this.__sink.abort(m) : undefined); };

  function TransformStream(tr) {
    tr = tr || {};
    var ctlR;
    this.readable = new ReadableStream({ start: function (c) { ctlR = c; } });
    var ctl = { enqueue: function (c) { ctlR.enqueue(c); }, error: function (e) { ctlR.error(e); }, terminate: function () { ctlR.close(); } };
    Object.defineProperty(ctl, 'desiredSize', { get: function () { return 1; } });
    this.writable = new WritableStream({
      start: function () { return tr.start ? tr.start(ctl) : undefined; },
      write: function (c) { return tr.transform ? tr.transform(c, ctl) : ctl.enqueue(c); },
      close: function () { return Promise.resolve(tr.flush ? tr.flush(ctl) : undefined).then(function () { ctlR.close(); }); },
      abort: function (e) { ctlR.error(e); }
    });
  }
  def(G, 'ReadableStream', ReadableStream); def(G, 'WritableStream', WritableStream); def(G, 'TransformStream', TransformStream);

  function TextDecoderStream(enc) {
    var d = new G.TextDecoder(enc || 'utf-8');
    var t = new TransformStream({
      transform: function (chunk, c) { var s = d.decode(chunk, { stream: true }); if (s) c.enqueue(s); },
      flush: function (c) { var s = d.decode(); if (s) c.enqueue(s); }
    });
    this.encoding = (enc || 'utf-8').toLowerCase(); this.readable = t.readable; this.writable = t.writable;
  }
  function TextEncoderStream() {
    var e = new G.TextEncoder();
    var t = new TransformStream({ transform: function (chunk, c) { c.enqueue(e.encode(String(chunk))); } });
    this.encoding = 'utf-8'; this.readable = t.readable; this.writable = t.writable;
  }
  def(G, 'TextDecoderStream', TextDecoderStream); def(G, 'TextEncoderStream', TextEncoderStream);

  // fetch: response.body passa a ser um stream (a resposta chega inteira, num pedaço só)
  function corpoComoStream(r) {
    var texto = r.__texto;
    try {
      Object.defineProperty(r, 'body', { configurable: true, enumerable: true, get: function () {
        if (!this.__stream) {
          this.__stream = new ReadableStream({ start: function (c) { if (texto) c.enqueue(new G.TextEncoder().encode(texto)); c.close(); } });
        }
        return this.__stream;
      } });
    } catch (e) {}
  }
  if (typeof G.fetch === 'function') {
    var fetch0 = G.fetch;
    forca(G, 'fetch', function () {
      return fetch0.apply(this, arguments).then(function (r) { if (r && r.__texto !== undefined) corpoComoStream(r); return r; });
    });
  }
  if (G.Response && G.Response.prototype && G.Response.prototype.clone) {
    var clone0 = G.Response.prototype.clone;
    G.Response.prototype.clone = function () { var r = clone0.call(this); if (this.__texto !== undefined) corpoComoStream(r); return r; };
  }

  // ---------- arquivos ----------
  function FileReader() {
    this.readyState = 0; this.result = null; this.error = null;
    this.onload = this.onerror = this.onloadend = this.onloadstart = this.onprogress = this.onabort = null; this.__l = {};
  }
  FileReader.EMPTY = 0; FileReader.LOADING = 1; FileReader.DONE = 2;
  FileReader.prototype.addEventListener = function (t, f) { (this.__l[t] = this.__l[t] || []).push(f); };
  FileReader.prototype.removeEventListener = function (t, f) { var l = this.__l[t] || [], i = l.indexOf(f); if (i >= 0) l.splice(i, 1); };
  FileReader.prototype.abort = function () { this.readyState = 2; };
  function emite(fr, tipo) {
    var e = new G.Event(tipo); e.target = fr;
    if (typeof fr['on' + tipo] === 'function') fr['on' + tipo](e);
    (fr.__l[tipo] || []).slice().forEach(function (f) { f.call(fr, e); });
  }
  function leitura(modo) {
    return function (blob) {
      var fr = this; fr.readyState = 1;
      depois(function () {
        emite(fr, 'loadstart');
        Promise.resolve(blob.text()).then(function (t) {
          if (modo === 'texto') fr.result = t;
          else if (modo === 'url') fr.result = 'data:' + (blob.type || 'application/octet-stream') + ';base64,' + G.btoa(unescape(encodeURIComponent(t)));
          else if (modo === 'binario') fr.result = unescape(encodeURIComponent(t));
          else fr.result = new G.TextEncoder().encode(t).buffer;
          fr.readyState = 2; emite(fr, 'load'); emite(fr, 'loadend');
        }, function (e) { fr.error = e; fr.readyState = 2; emite(fr, 'error'); emite(fr, 'loadend'); });
      });
    };
  }
  FileReader.prototype.readAsText = leitura('texto'); FileReader.prototype.readAsDataURL = leitura('url');
  FileReader.prototype.readAsBinaryString = leitura('binario'); FileReader.prototype.readAsArrayBuffer = leitura('buffer');
  def(G, 'FileReader', FileReader);

  // ---------- armazenamento, notificações e outros que só dizem "não" ----------
  // A requisição é um EventTarget de verdade: bibliotecas como a `idb` usam request.addEventListener('success'|'error').
  // Com um objeto simples isso dava TypeError e a página ficava esperando o banco sem nenhum erro visível.
  function pedidoFalho(nome) {
    var req = new G.EventTarget();
    req.result = undefined; req.error = null; req.readyState = 'pending'; req.onsuccess = null; req.onerror = null; req.onblocked = null; req.onupgradeneeded = null; req.source = null; req.transaction = null;
    depois(function () {
      req.readyState = 'done'; req.error = erroDom('Banco de dados indisponível neste navegador', nome || 'UnknownError');
      var e = new G.Event('error');
      try { req.dispatchEvent(e); } catch (x) {}
    });
    return req;
  }
  def(G, 'indexedDB', {
    open: function () { return pedidoFalho('UnknownError'); },
    deleteDatabase: function () { return pedidoFalho('UnknownError'); },
    databases: function () { return Promise.resolve([]); },
    cmp: function (a, b) { return a < b ? -1 : a > b ? 1 : 0; }
  });
  function Notification() { throw new TypeError("Failed to construct 'Notification': Illegal constructor"); }
  Notification.permission = 'denied'; Notification.maxActions = 0;
  Notification.requestPermission = function (cb) { if (typeof cb === 'function') cb('denied'); return Promise.resolve('denied'); };
  def(G, 'Notification', Notification);
  def(G, 'XMLSerializer', function XMLSerializer() {});
  G.XMLSerializer.prototype.serializeToString = function (n) { return n.nodeType === 9 && n.documentElement ? n.documentElement.outerHTML : (n.outerHTML !== undefined ? n.outerHTML : String(n.textContent)); };
  def(G, 'Audio', function Audio(src) {
    var a = G.document.createElement('audio');
    if (src) a.setAttribute('src', src);
    a.play = function () { return Promise.resolve(); }; a.pause = nada; a.load = nada;
    return a;
  });
  var nav = G.navigator;
  if (nav) {
    def(nav, 'geolocation', {
      getCurrentPosition: function (ok, no) { depois(function () { if (typeof no === 'function') no({ code: 1, message: 'User denied Geolocation', PERMISSION_DENIED: 1, POSITION_UNAVAILABLE: 2, TIMEOUT: 3 }); }); },
      watchPosition: function (ok, no) { this.getCurrentPosition(ok, no); return 0; },
      clearWatch: nada
    });
    // Web Locks: pedidos com o mesmo nome rodam um depois do outro (todos exclusivos); ifAvailable devolve null se já houver um.
    var cadeiasLocks = Object.create(null);
    def(nav, 'locks', {
      request: function (nome, a, b) {
        var cb = typeof a === 'function' ? a : b, opc = typeof a === 'function' ? {} : (a || {});
        if (typeof cb !== 'function') return Promise.reject(new TypeError("Failed to execute 'request' on 'LockManager': parameter 2 is not of type 'Function'."));
        nome = String(nome);
        if (opc.ifAvailable && cadeiasLocks[nome]) return Promise.resolve().then(function () { return cb(null); });
        var antes = cadeiasLocks[nome] || Promise.resolve();
        var atual = antes.then(function () { return cb({ name: nome, mode: opc.mode || 'exclusive' }); });
        var cauda = atual.then(function () {}, function () {});
        cadeiasLocks[nome] = cauda;
        cauda.then(function () { if (cadeiasLocks[nome] === cauda) delete cadeiasLocks[nome]; });
        return atual;
      },
      query: function () { return Promise.resolve({ held: [], pending: [] }); }
    });
    def(nav, 'storage', { estimate: function () { return Promise.resolve({ quota: 1073741824, usage: 0 }); }, persist: function () { return Promise.resolve(false); }, persisted: function () { return Promise.resolve(false); } });
  }
  if (G.Element && G.Element.prototype) {
    def(G.Element.prototype, 'hasPointerCapture', function () { return false; });
    def(G.Element.prototype, 'setPointerCapture', nada);
    def(G.Element.prototype, 'releasePointerCapture', nada);
    def(G.Element.prototype, 'getAnimations', function () { return []; });
  }

  // ---------- structuredClone ----------
  forca(G, 'structuredClone', function (v) {
    var vistos = new Map();
    function copia(x) {
      if (x === null || typeof x !== 'object') {
        if (typeof x === 'function' || typeof x === 'symbol') throw erroDom(String(x) + ' could not be cloned.', 'DataCloneError');
        return x;
      }
      if (vistos.has(x)) return vistos.get(x);
      var r;
      if (x instanceof Date) return new Date(x.getTime());
      if (x instanceof RegExp) return new RegExp(x.source, x.flags);
      if (x instanceof ArrayBuffer) return x.slice(0);
      if (ArrayBuffer.isView(x)) return new x.constructor(x.buffer.slice(0), x.byteOffset, x.length);
      if (x instanceof Map) { r = new Map(); vistos.set(x, r); x.forEach(function (val, k) { r.set(copia(k), copia(val)); }); return r; }
      if (x instanceof Set) { r = new Set(); vistos.set(x, r); x.forEach(function (val) { r.add(copia(val)); }); return r; }
      if (x instanceof Error) { r = new x.constructor(x.message); vistos.set(x, r); return r; }
      r = Array.isArray(x) ? [] : {};
      vistos.set(x, r);
      Object.keys(x).forEach(function (k) { r[k] = copia(x[k]); });
      return r;
    }
    return copia(v);
  });

  // ---------- crypto.subtle.digest (SHA-1 e SHA-256) ----------
  function bytesDe(d) {
    if (d instanceof ArrayBuffer) return new Uint8Array(d);
    if (ArrayBuffer.isView(d)) return new Uint8Array(d.buffer, d.byteOffset, d.byteLength);
    throw new TypeError('data must be a BufferSource');
  }
  function rotl(x, n) { return (x << n) | (x >>> (32 - n)); }
  function rotr(x, n) { return (x >>> n) | (x << (32 - n)); }
  function prepara(b) {
    var n = b.length, total = ((n + 9 + 63) >> 6) << 6, m = new Uint8Array(total);
    m.set(b); m[n] = 0x80;
    var bits = n * 8, dv = new DataView(m.buffer);
    dv.setUint32(total - 8, Math.floor(bits / 4294967296)); dv.setUint32(total - 4, bits >>> 0);
    return dv;
  }
  function sha1(b) {
    var dv = prepara(b), h0 = 0x67452301, h1 = 0xEFCDAB89, h2 = 0x98BADCFE, h3 = 0x10325476, h4 = 0xC3D2E1F0, w = new Array(80);
    for (var o = 0; o < dv.byteLength; o += 64) {
      for (var i = 0; i < 16; i++) w[i] = dv.getUint32(o + i * 4);
      for (i = 16; i < 80; i++) w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
      var a = h0, bb = h1, c = h2, d = h3, e = h4;
      for (i = 0; i < 80; i++) {
        var f, k;
        if (i < 20) { f = (bb & c) | (~bb & d); k = 0x5A827999; } else if (i < 40) { f = bb ^ c ^ d; k = 0x6ED9EBA1; }
        else if (i < 60) { f = (bb & c) | (bb & d) | (c & d); k = 0x8F1BBCDC; } else { f = bb ^ c ^ d; k = 0xCA62C1D6; }
        var t = (rotl(a, 5) + f + e + k + w[i]) | 0; e = d; d = c; c = rotl(bb, 30); bb = a; a = t;
      }
      h0 = (h0 + a) | 0; h1 = (h1 + bb) | 0; h2 = (h2 + c) | 0; h3 = (h3 + d) | 0; h4 = (h4 + e) | 0;
    }
    var out = new DataView(new ArrayBuffer(20));
    [h0, h1, h2, h3, h4].forEach(function (h, i) { out.setUint32(i * 4, h >>> 0); });
    return out.buffer;
  }
  var K256 = [0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2];
  function sha256(b) {
    var dv = prepara(b), h = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19], w = new Array(64);
    for (var o = 0; o < dv.byteLength; o += 64) {
      for (var i = 0; i < 16; i++) w[i] = dv.getUint32(o + i * 4);
      for (i = 16; i < 64; i++) {
        var s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3), s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) | 0;
      }
      var a = h[0], bb = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
      for (i = 0; i < 64; i++) {
        var S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25), ch = (e & f) ^ (~e & g), t1 = (hh + S1 + ch + K256[i] + w[i]) | 0;
        var S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22), mj = (a & bb) ^ (a & c) ^ (bb & c), t2 = (S0 + mj) | 0;
        hh = g; g = f; f = e; e = (d + t1) | 0; d = c; c = bb; bb = a; a = (t1 + t2) | 0;
      }
      h = [(h[0] + a) | 0, (h[1] + bb) | 0, (h[2] + c) | 0, (h[3] + d) | 0, (h[4] + e) | 0, (h[5] + f) | 0, (h[6] + g) | 0, (h[7] + hh) | 0];
    }
    var out = new DataView(new ArrayBuffer(32));
    h.forEach(function (x, i) { out.setUint32(i * 4, x >>> 0); });
    return out.buffer;
  }
  function naoSuportado(nome) { return function () { return Promise.reject(erroDom('Operação ' + nome + ' não é suportada', 'NotSupportedError')); }; }
  if (G.crypto && !G.crypto.subtle) {
    var subtle = {
      digest: function (alg, dados) {
        return new Promise(function (ok, no) {
          try {
            var nome = String(typeof alg === 'string' ? alg : alg && alg.name).toUpperCase().replace(/[^A-Z0-9]/g, ''), b = bytesDe(dados);
            if (nome === 'SHA256') ok(sha256(b)); else if (nome === 'SHA1') ok(sha1(b));
            else no(erroDom('Algoritmo não suportado: ' + nome, 'NotSupportedError'));
          } catch (e) { no(e); }
        });
      }
    };
    ['importKey', 'exportKey', 'generateKey', 'encrypt', 'decrypt', 'sign', 'verify', 'deriveBits', 'deriveKey', 'wrapKey', 'unwrapKey'].forEach(function (n) { subtle[n] = naoSuportado(n); });
    try { G.crypto.subtle = subtle; } catch (e) { forca(G.crypto, 'subtle', subtle); }
  }
  // Classes que os sites citam em instanceof ou em verificações de recurso (o ChatGPT falhava com "Can't find variable: CryptoKey").
  forma('CryptoKey', function () { return false; });
  forma('SubtleCrypto', function (v) { return !!v && typeof v.digest === 'function'; });
  forma('Crypto', function (v) { return !!v && typeof v.getRandomValues === 'function'; });
  // ---------- JavaScript que o iOS 15 ainda não tem ----------
  // Cada item só entra se o motor não tiver. Sites escritos para o Safari 17 usam estes recursos sem checar.
  // No modo `honesto` do perfil do site, nada disto é definido: alguns sites escolhem a versão do código pelo que existe
  // (e, vendo o recurso, mandam o código novo demais). Lá o navegador se apresenta como o iOS 15 de verdade.
  function pol(o, k, v) { if (o && typeof o[k] === 'undefined') { try { Object.defineProperty(o, k, { value: v, writable: true, configurable: true, enumerable: false }); } catch (e) {} } }
  if (!pagina.honesto) {
    pol(Promise, 'withResolvers', function () { var r = {}; r.promise = new Promise(function (a, b) { r.resolve = a; r.reject = b; }); return r; });
    pol(Promise, 'try', function (f) { var a = Array.prototype.slice.call(arguments, 1); return new Promise(function (ok) { ok(f.apply(undefined, a)); }); });
    pol(Array, 'fromAsync', async function (it, fn, th) {
      var out = [], i = 0, v;
      if (it && it[Symbol.asyncIterator]) { for await (v of it) out.push(fn ? await fn.call(th, v, i++) : v); }
      else if (it && it[Symbol.iterator]) { for (v of it) { v = await v; out.push(fn ? await fn.call(th, v, i++) : v); } }
      else { var n = it && it.length >>> 0; for (; i < n; i++) { v = await it[i]; out.push(fn ? await fn.call(th, v, i) : v); } }
      return out;
    });
    pol(Object, 'groupBy', function (it, fn) { var o = Object.create(null), i = 0; for (var v of it) { var k = fn(v, i++); (o[k] = o[k] || []).push(v); } return o; });
    pol(Map, 'groupBy', function (it, fn) { var m = new Map(), i = 0; for (var v of it) { var k = fn(v, i++); if (m.has(k)) m.get(k).push(v); else m.set(k, [v]); } return m; });
    pol(Object, 'hasOwn', function (o, k) { return Object.prototype.hasOwnProperty.call(Object(o), k); });
    var AP = Array.prototype;
    pol(AP, 'at', function (i) { i = Math.trunc(i) || 0; if (i < 0) i += this.length; return this[i]; });
    pol(AP, 'findLast', function (f, t) { for (var i = this.length - 1; i >= 0; i--) if (f.call(t, this[i], i, this)) return this[i]; return undefined; });
    pol(AP, 'findLastIndex', function (f, t) { for (var i = this.length - 1; i >= 0; i--) if (f.call(t, this[i], i, this)) return i; return -1; });
    pol(AP, 'toSorted', function (c) { return AP.slice.call(this).sort(c); });
    pol(AP, 'toReversed', function () { return AP.slice.call(this).reverse(); });
    pol(AP, 'toSpliced', function () { var c = AP.slice.call(this); AP.splice.apply(c, arguments); return c; });
    pol(AP, 'with', function (i, v) { var n = this.length, k = Math.trunc(i) || 0; if (k < 0) k += n; if (k < 0 || k >= n) throw new RangeError('Invalid index : ' + i); var c = AP.slice.call(this); c[k] = v; return c; });
    var SP = Set.prototype;
    function chaves(o) { var r = []; var it = o.keys(); for (var x = it.next(); !x.done; x = it.next()) r.push(x.value); return r; }
    pol(SP, 'union', function (o) { var r = new Set(this); chaves(o).forEach(function (v) { r.add(v); }); return r; });
    pol(SP, 'intersection', function (o) { var r = new Set(), self = this; chaves(o).forEach(function (v) { if (self.has(v)) r.add(v); }); return r; });
    pol(SP, 'difference', function (o) { var r = new Set(this); chaves(o).forEach(function (v) { r.delete(v); }); return r; });
    pol(SP, 'symmetricDifference', function (o) { var r = new Set(this), self = this; chaves(o).forEach(function (v) { if (self.has(v)) r.delete(v); else r.add(v); }); return r; });
    pol(SP, 'isSubsetOf', function (o) { var ok = true; this.forEach(function (v) { if (!o.has(v)) ok = false; }); return ok; });
    pol(SP, 'isSupersetOf', function (o) { var self = this; return chaves(o).every(function (v) { return self.has(v); }); });
    pol(SP, 'isDisjointFrom', function (o) { var self = this; return !chaves(o).some(function (v) { return self.has(v); }); });
    pol(String.prototype, 'isWellFormed', function () { var s = String(this); for (var i = 0; i < s.length; i++) { var c = s.charCodeAt(i); if (c >= 0xd800 && c <= 0xdbff) { var d = s.charCodeAt(i + 1); if (d >= 0xdc00 && d <= 0xdfff) i++; else return false; } else if (c >= 0xdc00 && c <= 0xdfff) return false; } return true; });
    pol(String.prototype, 'toWellFormed', function () { var s = String(this), o = ''; for (var i = 0; i < s.length; i++) { var c = s.charCodeAt(i); if (c >= 0xd800 && c <= 0xdbff) { var d = s.charCodeAt(i + 1); if (d >= 0xdc00 && d <= 0xdfff) { o += s.charAt(i) + s.charAt(i + 1); i++; } else o += '\ufffd'; } else if (c >= 0xdc00 && c <= 0xdfff) o += '\ufffd'; else o += s.charAt(i); } return o; });
    pol(Symbol, 'dispose', Symbol('Symbol.dispose')); pol(Symbol, 'asyncDispose', Symbol('Symbol.asyncDispose'));
    if (typeof ArrayBuffer === 'function') {
      pol(ArrayBuffer.prototype, 'transfer', function (n) { return this.slice(0, n === undefined ? this.byteLength : n); });
      pol(ArrayBuffer.prototype, 'transferToFixedLength', function (n) { return this.slice(0, n === undefined ? this.byteLength : n); });
    }
    if (G.URL) {
      pol(G.URL, 'canParse', function (u, b) { try { new G.URL(u, b); return true; } catch (e) { return false; } });
      pol(G.URL, 'parse', function (u, b) { try { return new G.URL(u, b); } catch (e) { return null; } });
    }
    if (G.AbortSignal && G.AbortController) pol(G.AbortSignal, 'any', function (lista) {
      var c = new G.AbortController(), arr = Array.prototype.slice.call(lista);
      for (var i = 0; i < arr.length; i++) { if (arr[i].aborted) { c.abort(arr[i].reason); return c.signal; } }
      arr.forEach(function (s) { s.addEventListener('abort', function () { if (!c.signal.aborted) c.abort(s.reason); }); });
      return c.signal;
    });
    // Iterator.prototype.map/filter/take/drop/flatMap/reduce/toArray/forEach/some/every/find
    var IterProto = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
    if (!IterProto.map) {
      var def2 = function (k, v) { try { Object.defineProperty(IterProto, k, { value: v, writable: true, configurable: true, enumerable: false }); } catch (e) {} };
      def2('map', function* (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) yield f(x.value, i++); });
      def2('filter', function* (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) if (f(x.value, i++)) yield x.value; });
      def2('take', function* (n) { if (n <= 0) return; var i = 0; for (var x = this.next(); !x.done; x = this.next()) { yield x.value; if (++i >= n) return; } });
      def2('drop', function* (n) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) if (i++ >= n) yield x.value; });
      def2('flatMap', function* (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) yield* f(x.value, i++); });
      def2('reduce', function (f, ini) { var acc = ini, i = 0, tem = arguments.length > 1; for (var x = this.next(); !x.done; x = this.next()) { if (!tem) { acc = x.value; tem = true; i++; continue; } acc = f(acc, x.value, i++); } return acc; });
      def2('toArray', function () { var r = []; for (var x = this.next(); !x.done; x = this.next()) r.push(x.value); return r; });
      def2('forEach', function (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) f(x.value, i++); });
      def2('some', function (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) if (f(x.value, i++)) return true; return false; });
      def2('every', function (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) if (!f(x.value, i++)) return false; return true; });
      def2('find', function (f) { var i = 0; for (var x = this.next(); !x.done; x = this.next()) if (f(x.value, i++)) return x.value; return undefined; });
      if (typeof G.Iterator === 'undefined') {
        var Iter = function Iterator() { if (new.target === Iter) throw new TypeError('Abstract class Iterator not directly constructable'); };
        Iter.prototype = IterProto;
        Iter.from = function (o) { var it = o && o[Symbol.iterator] ? o[Symbol.iterator]() : o; return it; };
        pol(G, 'Iterator', Iter);
      }
    }
  } else {
    // Modo honesto: o que o Safari 15 não tem, a página não vê.
    try { delete G.TextDecoderStream; delete G.TextEncoderStream; } catch (e) {}
    try { if (G.AbortSignal) { delete G.AbortSignal.timeout; delete G.AbortSignal.any; } } catch (e) {}
    // O RegExp não é trocado: sem o motor de reserva, um `new RegExp("(?<=a)b")` solto no início do app derruba a página inteira.
  }
  // ---------- compatibilidade ampliada (rodada 10): o que um navegador tem e o ambiente ainda não tinha ----------
  (function () {
    function oculto(o, k, v) { Object.defineProperty(o, k, { value: v, writable: true, configurable: true, enumerable: false }); }
    function ilegal() { throw new TypeError('Illegal constructor'); }
    // Classe que só existe para `instanceof` e `typeof` funcionarem: `teste` diz quando um objeto conta como instância.
    function classeSo(nome, teste) {
      if (G[nome] !== undefined) return;
      var C = function () { ilegal(); };
      Object.defineProperty(C, 'name', { value: nome });
      if (teste) { try { Object.defineProperty(C, Symbol.hasInstance, { value: function (x) { try { return !!x && teste(x); } catch (e) { return false; } } }); } catch (e) {} }
      forca(G, nome, C);
    }

    // ---- eventos ----
    function subEv(nome, padroes) {
      if (G[nome] !== undefined || typeof G.Event !== 'function') return;
      var C = function (t, i) {
        G.Event.call(this, t, i);
        for (var k in padroes) if (!(k in this)) this[k] = padroes[k];
      };
      C.prototype = Object.create(G.Event.prototype); C.prototype.constructor = C;
      Object.defineProperty(C, 'name', { value: nome });
      forca(G, nome, C);
    }
    subEv('ClipboardEvent', { clipboardData: null }); subEv('DragEvent', { dataTransfer: null });
    subEv('TransitionEvent', { propertyName: '', elapsedTime: 0, pseudoElement: '' }); subEv('AnimationEvent', { animationName: '', elapsedTime: 0, pseudoElement: '' });
    subEv('ProgressEvent', { lengthComputable: false, loaded: 0, total: 0 }); subEv('BeforeUnloadEvent', { returnValue: '' });
    subEv('PageTransitionEvent', { persisted: false }); subEv('CompositionEvent', { data: '' }); subEv('SubmitEvent', { submitter: null });
    subEv('FormDataEvent', { formData: null }); subEv('CloseEvent', { wasClean: false, code: 0, reason: '' });
    subEv('MediaQueryListEvent', { matches: false, media: '' }); subEv('ToggleEvent', { oldState: '', newState: '' });
    subEv('IDBVersionChangeEvent', { oldVersion: 0, newVersion: null });
    def(G, 'Touch', function Touch(i) {
      i = i || {}; this.identifier = i.identifier || 0; this.target = i.target || null;
      ['clientX', 'clientY', 'screenX', 'screenY', 'pageX', 'pageY', 'radiusX', 'radiusY', 'rotationAngle', 'force'].forEach(function (k) { this[k] = i[k] || 0; }, this);
    });

    // ---- elementos: propriedades que o navegador reflete dos atributos ----
    var P = G.Element && G.Element.prototype;
    if (P) {
      var propriedade = function (nome, desc) { if (!(nome in P)) Object.defineProperty(P, nome, { get: desc.get, set: desc.set, configurable: true, enumerable: true }); };
      var texto = function (nome, attr) {
        propriedade(nome, { get: function () { var v = this.getAttribute(attr); return v === null ? '' : v; }, set: function (v) { this.setAttribute(attr, String(v)); } });
      };
      var logico = function (nome, attr) {
        propriedade(nome, { get: function () { return this.hasAttribute(attr); }, set: function (v) { if (v) this.setAttribute(attr, ''); else this.removeAttribute(attr); } });
      };
      texto('lang', 'lang'); texto('dir', 'dir'); texto('accessKey', 'accesskey'); texto('nonce', 'nonce'); texto('slot', 'slot');
      texto('inputMode', 'inputmode'); texto('enterKeyHint', 'enterkeyhint'); texto('autocapitalize', 'autocapitalize');
      logico('inert', 'inert');
      var tag = function (el) { return String(el.tagName || '').toUpperCase(); };
      propriedade('tabIndex', {
        get: function () {
          var v = parseInt(this.getAttribute('tabindex'), 10); if (!isNaN(v)) return v;
          var t = tag(this); return (/^(BUTTON|INPUT|SELECT|TEXTAREA|SUMMARY|IFRAME)$/.test(t) || ((t === 'A' || t === 'AREA') && this.hasAttribute('href'))) ? 0 : -1;
        },
        set: function (v) { this.setAttribute('tabindex', String(Math.trunc(Number(v)) || 0)); }
      });
      propriedade('contentEditable', {
        get: function () { var v = this.getAttribute('contenteditable'); return v === null ? 'inherit' : (v === '' ? 'true' : v.toLowerCase()); },
        set: function (v) { v = String(v).toLowerCase(); if (v === 'inherit') this.removeAttribute('contenteditable'); else this.setAttribute('contenteditable', v); }
      });
      propriedade('isContentEditable', { get: function () {
        for (var n = this; n && n.getAttribute; n = n.parentNode) { var v = n.getAttribute('contenteditable'); if (v !== null) return v === '' || v.toLowerCase() === 'true' || v.toLowerCase() === 'plaintext-only'; }
        return false;
      } });
      propriedade('draggable', {
        get: function () { var v = this.getAttribute('draggable'); if (v !== null) return v.toLowerCase() === 'true'; var t = tag(this); return t === 'IMG' || (t === 'A' && this.hasAttribute('href')); },
        set: function (v) { this.setAttribute('draggable', v ? 'true' : 'false'); }
      });
      propriedade('translate', { get: function () { return String(this.getAttribute('translate')).toLowerCase() !== 'no'; }, set: function (v) { this.setAttribute('translate', v ? 'yes' : 'no'); } });
      propriedade('spellcheck', { get: function () { return String(this.getAttribute('spellcheck')).toLowerCase() !== 'false'; }, set: function (v) { this.setAttribute('spellcheck', v ? 'true' : 'false'); } });
      propriedade('offsetTop', { get: function () { return 0; } }); propriedade('offsetLeft', { get: function () { return 0; } });
      propriedade('outerText', { get: function () { return this.innerText; }, set: function (v) { this.textContent = String(v); } });
      if (!P.scrollIntoViewIfNeeded) forca(P, 'scrollIntoViewIfNeeded', function () { if (typeof this.scrollIntoView === 'function') this.scrollIntoView(); });
      if (!P.scroll) forca(P, 'scroll', function () { if (typeof this.scrollTo === 'function') this.scrollTo.apply(this, arguments); });
      // shadowRoot: null (e não undefined) enquanto não há raiz aberta; o attachShadow grava o valor próprio.
      if (!Object.prototype.hasOwnProperty.call(P, 'shadowRoot')) Object.defineProperty(P, 'shadowRoot', { configurable: true, enumerable: true, get: function () { return null; }, set: function (v) { Object.defineProperty(this, 'shadowRoot', { value: v, writable: true, configurable: true, enumerable: true }); } });
      // Reflexo ARIA (ariaLabel, ariaHidden...): null enquanto o atributo não existe.
      ['ariaLabel', 'ariaHidden', 'ariaExpanded', 'ariaChecked', 'ariaSelected', 'ariaDisabled', 'ariaPressed', 'ariaLive', 'ariaBusy', 'ariaCurrent', 'ariaHasPopup', 'ariaModal', 'ariaDescription', 'ariaPlaceholder', 'ariaRoleDescription', 'ariaOrientation', 'ariaValueNow', 'ariaValueText', 'ariaValueMin', 'ariaValueMax', 'ariaRequired', 'ariaReadOnly', 'ariaInvalid', 'ariaMultiSelectable', 'ariaAtomic', 'ariaRelevant', 'ariaKeyShortcuts', 'ariaAutoComplete', 'ariaLevel', 'ariaSetSize', 'ariaPosInSet', 'ariaColCount', 'ariaRowCount', 'ariaColIndex', 'ariaRowIndex', 'ariaSort', 'ariaOrientation'].forEach(function (n) {
        var attr = 'aria-' + n.slice(4).toLowerCase();
        propriedade(n, { get: function () { var v = this.getAttribute(attr); return v === null ? null : v; }, set: function (v) { if (v === null || v === undefined) this.removeAttribute(attr); else this.setAttribute(attr, String(v)); } });
      });
    }

    // ---- documento ----
    var doc = G.document;
    if (doc) {
      if (doc.implementation === undefined) {
        var novoDoc = function (titulo) {
          var d = new G.DOMParser().parseFromString('<!DOCTYPE html><html><head><title></title></head><body></body></html>', 'text/html');
          if (titulo !== undefined) { try { d.title = String(titulo); } catch (e) {} }
          return d;
        };
        var impl = { createHTMLDocument: novoDoc, createDocument: function () { return novoDoc(); }, hasFeature: function () { return true; },
          createDocumentType: function (n, p, s) { return { nodeType: 10, nodeName: String(n), name: String(n), publicId: String(p || ''), systemId: String(s || '') }; } };
        forca(G, 'DOMImplementation', function DOMImplementation() { ilegal(); });
        try { Object.defineProperty(G.DOMImplementation, Symbol.hasInstance, { value: function (x) { return x === impl; } }); } catch (e) {}
        try { Object.defineProperty(doc, 'implementation', { value: impl, configurable: true }); } catch (e) {}
      }
      def(doc, 'designMode', 'off'); def(doc, 'dir', ''); def(doc, 'lastModified', '');
      def(doc, 'fullscreenElement', null); def(doc, 'webkitFullscreenElement', null); def(doc, 'pictureInPictureElement', null);
      def(doc, 'exitFullscreen', function () { return Promise.resolve(); });
      def(doc, 'elementsFromPoint', function (x, y) { var e = typeof doc.elementFromPoint === 'function' ? doc.elementFromPoint(x, y) : null; return e ? [e] : []; });
      def(doc, 'caretRangeFromPoint', function () { return null; }); def(doc, 'caretPositionFromPoint', function () { return null; });
      def(doc, 'queryCommandSupported', function () { return false; }); def(doc, 'queryCommandEnabled', function () { return false; });
      def(doc, 'hasStorageAccess', function () { return Promise.resolve(true); }); def(doc, 'requestStorageAccess', function () { return Promise.resolve(); });
    }

    // ---- classes que só aparecem em instanceof ----
    var armaz = function (x) { return x === G.localStorage || x === G.sessionStorage; };
    classeSo('Storage', armaz);
    classeSo('Performance', function (x) { return x === G.performance; });
    classeSo('PerformanceEntry', function (x) { return typeof x.entryType === 'string' && typeof x.startTime === 'number'; });
    classeSo('PerformanceMark', function (x) { return x.entryType === 'mark'; });
    classeSo('PerformanceMeasure', function (x) { return x.entryType === 'measure'; });
    classeSo('PerformanceNavigationTiming', function (x) { return x.entryType === 'navigation'; });
    classeSo('PerformancePaintTiming', function (x) { return x.entryType === 'paint'; });
    classeSo('PerformanceResourceTiming', function (x) { return x.entryType === 'resource'; });
    classeSo('CharacterData', function (x) { return x.nodeType === 3 || x.nodeType === 4 || x.nodeType === 7 || x.nodeType === 8; });
    classeSo('Attr', function (x) { return x.nodeType === 2; });
    classeSo('NamedNodeMap', function () { return false; });
    classeSo('ShadowRoot', function (x) { return x.__host !== undefined && x.nodeType === 11; });
    classeSo('FileList', function (x) { return Object.prototype.toString.call(x) === '[object FileList]'; });
    classeSo('ReadableStreamDefaultReader', function (x) { return typeof x.read === 'function' && typeof x.releaseLock === 'function' && typeof x.cancel === 'function' && !('write' in x); });
    classeSo('WritableStreamDefaultWriter', function (x) { return typeof x.write === 'function' && typeof x.releaseLock === 'function'; });
    classeSo('Clipboard', function (x) { return x === G.navigator.clipboard; });
    classeSo('Permissions', function (x) { return x === G.navigator.permissions; });
    classeSo('Geolocation', function (x) { return x === G.navigator.geolocation; });
    classeSo('LockManager', function (x) { return x === G.navigator.locks; });
    classeSo('StyleSheet', function (x) { return G.CSSStyleSheet && x instanceof G.CSSStyleSheet; });
    ['CSSRule', 'CSSStyleRule', 'CSSMediaRule', 'CSSKeyframesRule', 'CSSRuleList', 'StyleSheetList', 'NodeIterator', 'AbstractRange', 'ServiceWorker', 'ServiceWorkerRegistration', 'SharedWorker', 'PermissionStatus', 'ScreenOrientation', 'Lock'].forEach(function (n) { classeSo(n, null); });
    def(G, 'StaticRange', function StaticRange(i) { i = i || {}; this.startContainer = i.startContainer; this.startOffset = i.startOffset | 0; this.endContainer = i.endContainer; this.endOffset = i.endOffset | 0; this.collapsed = this.startContainer === this.endContainer && this.startOffset === this.endOffset; });
    def(G, 'DOMPoint', function DOMPoint(x, y, z, w) { this.x = +x || 0; this.y = +y || 0; this.z = +z || 0; this.w = w === undefined ? 1 : +w; });
    def(G, 'CountQueuingStrategy', function CountQueuingStrategy(o) { this.highWaterMark = o && o.highWaterMark !== undefined ? +o.highWaterMark : 1; });
    def(G, 'ByteLengthQueuingStrategy', function ByteLengthQueuingStrategy(o) { this.highWaterMark = o && o.highWaterMark !== undefined ? +o.highWaterMark : 1; });
    if (G.CountQueuingStrategy) G.CountQueuingStrategy.prototype.size = function () { return 1; };
    if (G.ByteLengthQueuingStrategy) G.ByteLengthQueuingStrategy.prototype.size = function (c) { return c && c.byteLength; };
    // DOMMatrix só com as seis posições 2D: lê "matrix(a,b,c,d,e,f)" e "none"; translate/scale/multiply devolvem outra matriz.
    if (G.DOMMatrix === undefined) {
      var M = function DOMMatrix(init) {
        var v = [1, 0, 0, 1, 0, 0];
        if (typeof init === 'string') { var m = /^matrix\(([^)]*)\)$/.exec(init.trim()); if (m) { var n = m[1].split(',').map(Number); if (n.length === 6 && n.every(isFinite)) v = n; } }
        else if (Array.isArray(init) && init.length === 6) v = init.map(Number);
        var s = this; ['a', 'b', 'c', 'd', 'e', 'f'].forEach(function (k, i) { s[k] = v[i]; });
      };
      var alias = { m11: 'a', m12: 'b', m21: 'c', m22: 'd', m41: 'e', m42: 'f' };
      Object.keys(alias).forEach(function (k) { Object.defineProperty(M.prototype, k, { get: function () { return this[alias[k]]; }, set: function (x) { this[alias[k]] = x; } }); });
      Object.defineProperty(M.prototype, 'is2D', { get: function () { return true; } });
      Object.defineProperty(M.prototype, 'isIdentity', { get: function () { return this.a === 1 && this.b === 0 && this.c === 0 && this.d === 1 && this.e === 0 && this.f === 0; } });
      M.prototype.multiply = function (o) { return new M([this.a * o.a + this.c * o.b, this.b * o.a + this.d * o.b, this.a * o.c + this.c * o.d, this.b * o.c + this.d * o.d, this.a * o.e + this.c * o.f + this.e, this.b * o.e + this.d * o.f + this.f]); };
      M.prototype.translate = function (x, y) { return this.multiply(new M([1, 0, 0, 1, +x || 0, +y || 0])); };
      M.prototype.scale = function (x, y) { return this.multiply(new M([+x, 0, 0, y === undefined ? +x : +y, 0, 0])); };
      M.prototype.toString = function () { return 'matrix(' + [this.a, this.b, this.c, this.d, this.e, this.f].join(', ') + ')'; };
      forca(G, 'DOMMatrix', M); def(G, 'WebKitCSSMatrix', M);
    }

    // ---- URL.createObjectURL (e fetch de blob:) ----
    var blobs = Object.create(null), nBlob = 0;
    if (G.URL && typeof G.URL.createObjectURL !== 'function') {
      forca(G.URL, 'createObjectURL', function (b) { var u = 'blob:' + ((G.location && G.location.origin) || 'null') + '/nusky-' + (++nBlob).toString(16); blobs[u] = b; return u; });
      forca(G.URL, 'revokeObjectURL', function (u) { delete blobs[String(u)]; });
      var fetchBase = G.fetch;
      if (typeof fetchBase === 'function' && typeof G.Response === 'function') {
        forca(G, 'fetch', function (entrada) {
          var u = typeof entrada === 'string' ? entrada : (entrada && entrada.url) || String(entrada);
          if (/^blob:/i.test(u)) { var b = blobs[u]; return b ? Promise.resolve(new G.Response(b)) : Promise.reject(new TypeError('Load failed')); }
          return fetchBase.apply(this, arguments);
        });
      }
    }

    // ---- navigator: Clipboard completo (read/write) ----
    var nv = G.navigator;
    if (nv && nv.clipboard) {
      if (typeof nv.clipboard.read !== 'function') nv.clipboard.read = function () { return Promise.resolve([]); };
      if (typeof nv.clipboard.write !== 'function') nv.clipboard.write = function () { return Promise.resolve(); };
    }
    def(G, 'ClipboardItem', function ClipboardItem(itens) {
      var self = this; this.__itens = itens || {}; this.presentationStyle = 'unspecified';
      Object.defineProperty(this, 'types', { get: function () { return Object.keys(self.__itens); } });
    });
    if (G.ClipboardItem) G.ClipboardItem.prototype.getType = function (t) { var v = this.__itens[t]; return v === undefined ? Promise.reject(erroDom('The type was not found', 'NotFoundError')) : Promise.resolve(v); };
  })();

  // ---------- IndexedDB na memória (rodada 10) ----------
  // Bancos, lojas, índices, cursores e transações de verdade, mas só enquanto a página está aberta (nada vai para o disco).
  // Antes, indexedDB.open() sempre falhava e cada site precisava cair no plano B.
  (function () {
    function oculto(o, k, v) { Object.defineProperty(o, k, { value: v, writable: true, configurable: true, enumerable: false }); }
    function ex(msg, nome) { return erroDom(msg, nome); }
    var ET = G.EventTarget && G.EventTarget.prototype;
    if (!ET || typeof G.Event !== 'function') return;
    var bancos = Object.create(null);

    // ---- chaves ----
    function bytes(x) { return x instanceof ArrayBuffer ? new Uint8Array(x) : new Uint8Array(x.buffer, x.byteOffset, x.byteLength); }
    function tipoK(x) {
      if (typeof x === 'number') return isNaN(x) ? 0 : 1;
      if (x instanceof Date) return isNaN(x.getTime()) ? 0 : 2;
      if (typeof x === 'string') return 3;
      if (x instanceof ArrayBuffer || ArrayBuffer.isView(x)) return 4;
      if (Array.isArray(x)) { for (var i = 0; i < x.length; i++) if (!tipoK(x[i])) return 0; return 5; }
      return 0;
    }
    function cmpK(a, b) {
      var ta = tipoK(a), tb = tipoK(b);
      if (ta !== tb) return ta < tb ? -1 : 1;
      var i;
      if (ta === 2) { a = a.getTime(); b = b.getTime(); }
      if (ta === 1 || ta === 2 || ta === 3) return a < b ? -1 : a > b ? 1 : 0;
      if (ta === 4) { var x = bytes(a), y = bytes(b), n = Math.min(x.length, y.length); for (i = 0; i < n; i++) if (x[i] !== y[i]) return x[i] < y[i] ? -1 : 1; return x.length < y.length ? -1 : x.length > y.length ? 1 : 0; }
      if (ta === 5) { var m = Math.min(a.length, b.length); for (i = 0; i < m; i++) { var c = cmpK(a[i], b[i]); if (c) return c; } return a.length < b.length ? -1 : a.length > b.length ? 1 : 0; }
      return 0;
    }
    function busca(reg, k) {
      var lo = 0, hi = reg.length - 1;
      while (lo <= hi) { var m = (lo + hi) >> 1, c = cmpK(reg[m].k, k); if (c < 0) lo = m + 1; else if (c > 0) hi = m - 1; else return m; }
      return -(lo + 1);
    }
    function caminho(valor, kp) {
      if (Array.isArray(kp)) { var r = []; for (var i = 0; i < kp.length; i++) { var x = caminho(valor, kp[i]); if (x === undefined) return undefined; r.push(x); } return r; }
      if (kp === '') return valor;
      var ps = String(kp).split('.'), cur = valor;
      for (var j = 0; j < ps.length; j++) {
        if (cur === null || cur === undefined) return undefined;
        if (typeof cur === 'string' && ps[j] === 'length') { cur = cur.length; continue; }
        if (typeof cur !== 'object' && typeof cur !== 'function') return undefined;
        if (!(ps[j] in cur)) return undefined;
        cur = cur[ps[j]];
      }
      return cur;
    }
    function gravarCaminho(valor, kp, chave) {
      var ps = String(kp).split('.'), cur = valor;
      for (var i = 0; i < ps.length - 1; i++) { if (cur[ps[i]] === null || typeof cur[ps[i]] !== 'object') cur[ps[i]] = {}; cur = cur[ps[i]]; }
      cur[ps[ps.length - 1]] = chave;
    }
    function caminhoValido(kp) {
      if (Array.isArray(kp)) return kp.length > 0 && kp.every(function (p) { return typeof p === 'string' && caminhoValido(p); });
      return typeof kp === 'string' && (kp === '' || /^[A-Za-z_$][\w$]*(\.[A-Za-z_$][\w$]*)*$/.test(kp));
    }
    function clonar(v) { try { return G.structuredClone(v); } catch (e) { throw ex('The object could not be cloned.', 'DataCloneError'); } }

    // ---- faixas ----
    function IDBKeyRange() { throw new TypeError('Illegal constructor'); }
    function faixaNova(lo, up, lo_a, up_a) { var f = Object.create(IDBKeyRange.prototype); f.lower = lo; f.upper = up; f.lowerOpen = !!lo_a; f.upperOpen = !!up_a; return f; }
    function chaveOuErro(v) { if (!tipoK(v)) throw ex('The parameter is not a valid key.', 'DataError'); return v; }
    IDBKeyRange.only = function (v) { chaveOuErro(v); return faixaNova(v, v, false, false); };
    IDBKeyRange.lowerBound = function (v, a) { chaveOuErro(v); return faixaNova(v, undefined, a, true); };
    IDBKeyRange.upperBound = function (v, a) { chaveOuErro(v); return faixaNova(undefined, v, true, a); };
    IDBKeyRange.bound = function (lo, up, lo_a, up_a) {
      chaveOuErro(lo); chaveOuErro(up);
      var c = cmpK(lo, up); if (c > 0 || (c === 0 && (lo_a || up_a))) throw ex('The lower key is greater than the upper key.', 'DataError');
      return faixaNova(lo, up, lo_a, up_a);
    };
    function inclui(f, k) {
      if (f.lower !== undefined) { var c = cmpK(k, f.lower); if (c < 0 || (c === 0 && f.lowerOpen)) return false; }
      if (f.upper !== undefined) { var d = cmpK(k, f.upper); if (d > 0 || (d === 0 && f.upperOpen)) return false; }
      return true;
    }
    IDBKeyRange.prototype.includes = function (k) { chaveOuErro(k); return inclui(this, k); };
    function consulta(q) {
      if (q === undefined || q === null) return null;
      if (q instanceof IDBKeyRange) return q;
      chaveOuErro(q); return faixaNova(q, q, false, false);
    }
    function lista(a) {
      var l = a.slice().sort();
      Object.defineProperty(l, 'contains', { value: function (n) { return this.indexOf(String(n)) >= 0; } });
      Object.defineProperty(l, 'item', { value: function (i) { return i >= 0 && i < this.length ? this[i] : null; } });
      return l;
    }

    // ---- eventos e pedidos ----
    function emitir(alvo, tipo, bolha, cancelavel, extra) {
      var e = new G.Event(tipo, { bubbles: bolha, cancelable: cancelavel });
      if (extra) for (var k in extra) e[k] = extra[k];
      try { alvo.dispatchEvent(e); } catch (x) {}
      return e;
    }
    function classe(nome, pai) {
      var C = function () { throw new TypeError('Illegal constructor'); };
      C.prototype = Object.create(pai || ET); C.prototype.constructor = C;
      Object.defineProperty(C, 'name', { value: nome });
      return C;
    }
    var IDBRequest = classe('IDBRequest'), IDBOpenDBRequest = classe('IDBOpenDBRequest', IDBRequest.prototype),
      IDBTransaction = classe('IDBTransaction'), IDBDatabase = classe('IDBDatabase'), IDBFactory = classe('IDBFactory', Object.prototype),
      IDBObjectStore = classe('IDBObjectStore', Object.prototype), IDBIndex = classe('IDBIndex', Object.prototype),
      IDBCursor = classe('IDBCursor', Object.prototype), IDBCursorWithValue = classe('IDBCursorWithValue', IDBCursor.prototype);
    function novoReq(fonte, tx, proto) {
      var r = Object.create(proto || IDBRequest.prototype);
      r.result = undefined; r.error = null; r.source = fonte || null; r.transaction = tx || null; r.readyState = 'pending'; r.onsuccess = null; r.onerror = null;
      oculto(r, 'parentNode', tx || null);
      return r;
    }

    // ---- transações ----
    function novaTx(db, nomes, modo) {
      var t = Object.create(IDBTransaction.prototype);
      t.db = db; t.mode = modo; t.error = null; t.durability = 'default'; t.oncomplete = null; t.onerror = null; t.onabort = null;
      oculto(t, 'parentNode', db); oculto(t, '__nomes', nomes); oculto(t, '__fila', []); oculto(t, '__fim', false); oculto(t, '__agendado', false);
      oculto(t, '__lojas', Object.create(null)); oculto(t, '__desfazer', []); oculto(t, '__aoCompletar', null); oculto(t, '__aoAbortar', null);
      Object.defineProperty(t, 'objectStoreNames', { get: function () { return lista(t.__nomes); }, enumerable: true });
      tick(t);
      return t;
    }
    function tick(t) { if (t.__agendado) return; t.__agendado = true; depois(function () { t.__agendado = false; passo(t); }); }
    function ativa(t) { if (t.__fim) throw ex('The transaction has finished.', 'TransactionInactiveError'); }
    function enfileirar(t, req, fn) { t.__fila.push({ req: req, fn: fn }); tick(t); return req; }
    function passo(t) {
      if (t.__fim) return;
      var op = t.__fila.shift();
      if (!op) { t.__fim = true; emitir(t, 'complete', false, false); if (t.__aoCompletar) t.__aoCompletar(); return; }
      var res, falha = null;
      try { res = op.fn(); } catch (e) { falha = e; }
      var req = op.req; req.readyState = 'done';
      if (falha) {
        req.result = undefined; req.error = falha;
        var ev = emitir(req, 'error', true, true);
        if (!ev.defaultPrevented) { abortar(t, falha); return; }
      } else { req.result = res; req.error = null; emitir(req, 'success', false, false); }
      tick(t);
    }
    function abortar(t, erro) {
      if (t.__fim) return;
      t.__fim = true; t.error = erro || null;
      for (var i = t.__desfazer.length - 1; i >= 0; i--) { try { t.__desfazer[i](); } catch (e) {} }
      var pend = t.__fila; t.__fila = [];
      // Os eventos saem depois, como no navegador: assim quem chama abort() ainda consegue registrar o onabort.
      depois(function () {
        pend.forEach(function (op) { op.req.readyState = 'done'; op.req.error = ex('The transaction was aborted, so the request cannot be fulfilled.', 'AbortError'); emitir(op.req, 'error', true, false); });
        emitir(t, 'abort', true, false);
        if (t.__aoAbortar) t.__aoAbortar();
      });
    }
    IDBTransaction.prototype.objectStore = function (n) {
      if (this.__fim) throw ex('The transaction has finished.', 'InvalidStateError');
      n = String(n); if (this.__nomes.indexOf(n) < 0 || !this.db.__banco.lojas[n]) throw ex('The specified object store was not found.', 'NotFoundError');
      return this.__lojas[n] || (this.__lojas[n] = lojaApi(this.db.__banco.lojas[n], this));
    };
    IDBTransaction.prototype.abort = function () { if (this.__fim) throw ex('The transaction has already been completed or aborted.', 'InvalidStateError'); abortar(this, null); };
    IDBTransaction.prototype.commit = function () { if (this.__fim) throw ex('The transaction has already been completed or aborted.', 'InvalidStateError'); };

    // ---- índices ----
    function chavesIdx(ind, v) {
      var ik = caminho(v, ind.keyPath);
      if (ik === undefined) return [];
      if (ind.multiEntry && Array.isArray(ik)) {
        var out = [];
        ik.forEach(function (k) { if (tipoK(k) && !out.some(function (o) { return cmpK(o, k) === 0; })) out.push(k); });
        return out;
      }
      return tipoK(ik) ? [ik] : [];
    }
    function entradasIdx(ind) {
      var out = [];
      ind.loja.registros.forEach(function (r) { chavesIdx(ind, r.v).forEach(function (ik) { out.push({ k: ik, pk: r.k, v: r.v }); }); });
      out.sort(function (a, b) { return cmpK(a.k, b.k) || cmpK(a.pk, b.pk); });
      return out;
    }
    function verificarUnicos(l, pk, valor) {
      l.ordemInd.forEach(function (nome) {
        var ind = l.indices[nome]; if (!ind.unique) return;
        var novas = chavesIdx(ind, valor); if (!novas.length) return;
        l.registros.forEach(function (r) {
          if (cmpK(r.k, pk) === 0) return;
          chavesIdx(ind, r.v).forEach(function (ik) { if (novas.some(function (n) { return cmpK(n, ik) === 0; })) throw ex('Unable to add key to index \'' + nome + '\': at least one key does not satisfy the uniqueness requirements.', 'ConstraintError'); });
        });
      });
    }

    // ---- lojas ----
    function lojaApi(l, tx) {
      var s = Object.create(IDBObjectStore.prototype);
      s.name = l.nome; s.keyPath = l.keyPath; s.autoIncrement = l.autoIncrement; s.transaction = tx;
      oculto(s, '__l', l); oculto(s, '__ind', Object.create(null));
      Object.defineProperty(s, 'indexNames', { get: function () { return lista(l.ordemInd); }, enumerable: true });
      return s;
    }
    function lerArg(args, n, nome) { if (args.length < n) throw new TypeError("Failed to execute '" + nome + "' on 'IDBObjectStore': " + n + " argument" + (n > 1 ? 's' : '') + " required, but only " + args.length + " present."); }
    function escrita(s) { ativa(s.transaction); if (s.transaction.mode === 'readonly') throw ex('The transaction is read-only.', 'ReadOnlyError'); }
    function gravar(s, v, k, soNovo, interno) {
      escrita(s);
      var l = s.__l, tx = s.transaction;
      if (!interno) {
        if (l.keyPath !== null && k !== undefined) throw ex('The object store uses in-line keys and the key parameter was provided.', 'DataError');
        if (l.keyPath === null && k === undefined && !l.autoIncrement) throw ex('The object store uses out-of-line keys and has no key generator and the key parameter was not provided.', 'DataError');
        if (k !== undefined) chaveOuErro(k);
      }
      var copia = clonar(v), chave = k;
      if (l.keyPath !== null) {
        if (interno) gravarCaminho(copia, l.keyPath, k);
        else {
          var kk = caminho(copia, l.keyPath);
          if (kk !== undefined) { if (!tipoK(kk)) throw ex('Evaluating the object store\'s key path yielded a value that is not a valid key.', 'DataError'); chave = kk; }
          else if (!l.autoIncrement) throw ex('Evaluating the object store\'s key path did not yield a value.', 'DataError');
        }
      }
      return enfileirar(tx, novoReq(s, tx), function () {
        var ch = chave;
        if (ch === undefined) { ch = l.prox++; if (l.keyPath !== null) gravarCaminho(copia, l.keyPath, ch); }
        else if (typeof ch === 'number' && l.autoIncrement && ch >= l.prox) l.prox = Math.floor(ch) + 1;
        var i = busca(l.registros, ch);
        if (i >= 0 && soNovo) throw ex('Unable to add key to index: a record with that key already exists.', 'ConstraintError');
        verificarUnicos(l, ch, copia);
        var antigo = i >= 0 ? l.registros[i] : null;
        if (i >= 0) l.registros[i] = { k: ch, v: copia }; else l.registros.splice(-i - 1, 0, { k: ch, v: copia });
        tx.__desfazer.push(function () { var j = busca(l.registros, ch); if (antigo) { if (j >= 0) l.registros[j] = antigo; } else if (j >= 0) l.registros.splice(j, 1); });
        return ch;
      });
    }
    function leitura(s, args, nome, fn) {
      lerArg(args, 1, nome); ativa(s.transaction);
      var f = consulta(args[0]); if (f === null && (nome === 'get' || nome === 'getKey' || nome === 'delete')) throw ex('The parameter is not a valid key.', 'DataError');
      return enfileirar(s.transaction, novoReq(s, s.transaction), function () { return fn(f); });
    }
    function dosRegistros(l, f) { return f ? l.registros.filter(function (r) { return inclui(f, r.k); }) : l.registros; }
    IDBObjectStore.prototype.add = function (v, k) { lerArg(arguments, 1, 'add'); return gravar(this, v, k, true); };
    IDBObjectStore.prototype.put = function (v, k) { lerArg(arguments, 1, 'put'); return gravar(this, v, k, false); };
    IDBObjectStore.prototype.get = function () { var l = this.__l; return leitura(this, arguments, 'get', function (f) { var r = dosRegistros(l, f)[0]; return r ? clonar(r.v) : undefined; }); };
    IDBObjectStore.prototype.getKey = function () { var l = this.__l; return leitura(this, arguments, 'getKey', function (f) { var r = dosRegistros(l, f)[0]; return r ? r.k : undefined; }); };
    function todos(s, q, n, comValor) {
      ativa(s.transaction); var f = consulta(q), l = s.__l, max = n === undefined || n === null || n === 0 ? Infinity : n >>> 0;
      return enfileirar(s.transaction, novoReq(s, s.transaction), function () { return dosRegistros(l, f).slice(0, max).map(function (r) { return comValor ? clonar(r.v) : r.k; }); });
    }
    IDBObjectStore.prototype.getAll = function (q, n) { return todos(this, q, n, true); };
    IDBObjectStore.prototype.getAllKeys = function (q, n) { return todos(this, q, n, false); };
    IDBObjectStore.prototype.count = function (q) { ativa(this.transaction); var f = consulta(q), l = this.__l; return enfileirar(this.transaction, novoReq(this, this.transaction), function () { return dosRegistros(l, f).length; }); };
    IDBObjectStore.prototype.delete = function () {
      escrita(this); var l = this.__l, tx = this.transaction;
      return leitura(this, arguments, 'delete', function (f) {
        var tira = dosRegistros(l, f).slice(), todosReg = l.registros.slice();
        l.registros = l.registros.filter(function (r) { return tira.indexOf(r) < 0; });
        tx.__desfazer.push(function () { l.registros = todosReg; });
        return undefined;
      });
    };
    IDBObjectStore.prototype.clear = function () {
      escrita(this); var l = this.__l, tx = this.transaction;
      return enfileirar(tx, novoReq(this, tx), function () { var antes = l.registros; l.registros = []; tx.__desfazer.push(function () { l.registros = antes; }); return undefined; });
    };
    IDBObjectStore.prototype.index = function (n) {
      ativa(this.transaction); n = String(n); var ind = this.__l.indices[n];
      if (!ind) throw ex('The specified index was not found.', 'NotFoundError');
      return this.__ind[n] || (this.__ind[n] = indiceApi(ind, this));
    };
    IDBObjectStore.prototype.createIndex = function (n, kp, opc) {
      var vt = this.transaction; if (vt.mode !== 'versionchange' || vt.__fim) throw ex('The database is not running a version change transaction.', 'InvalidStateError');
      n = String(n); var l = this.__l; opc = opc || {};
      if (l.indices[n]) throw ex('An index with the specified name already exists.', 'ConstraintError');
      if (!caminhoValido(kp)) throw ex('The keyPath argument contains an invalid key path.', 'SyntaxError');
      if (Array.isArray(kp) && opc.multiEntry) throw ex('The keyPath argument was an array and the multiEntry option is true.', 'InvalidAccessError');
      l.indices[n] = { nome: n, keyPath: kp, unique: !!opc.unique, multiEntry: !!opc.multiEntry, loja: l }; l.ordemInd.push(n);
      vt.__desfazer.push(function () { delete l.indices[n]; l.ordemInd.splice(l.ordemInd.indexOf(n), 1); });
      return this.index(n);
    };
    IDBObjectStore.prototype.deleteIndex = function (n) {
      var vt = this.transaction; if (vt.mode !== 'versionchange' || vt.__fim) throw ex('The database is not running a version change transaction.', 'InvalidStateError');
      n = String(n); var l = this.__l, ind = l.indices[n]; if (!ind) throw ex('The specified index was not found.', 'NotFoundError');
      delete l.indices[n]; l.ordemInd.splice(l.ordemInd.indexOf(n), 1); delete this.__ind[n];
      vt.__desfazer.push(function () { l.indices[n] = ind; l.ordemInd.push(n); });
    };

    // ---- índices (API) ----
    function indiceApi(ind, sApi) {
      var x = Object.create(IDBIndex.prototype);
      x.name = ind.nome; x.keyPath = ind.keyPath; x.unique = ind.unique; x.multiEntry = ind.multiEntry; x.objectStore = sApi;
      oculto(x, '__i', ind); return x;
    }
    function dosIdx(ind, f) { var e = entradasIdx(ind); return f ? e.filter(function (r) { return inclui(f, r.k); }) : e; }
    IDBIndex.prototype.get = function () { var ind = this.__i; return leitura(this.objectStore, arguments, 'get', function (f) { var r = dosIdx(ind, f)[0]; return r ? clonar(r.v) : undefined; }); };
    IDBIndex.prototype.getKey = function () { var ind = this.__i; return leitura(this.objectStore, arguments, 'getKey', function (f) { var r = dosIdx(ind, f)[0]; return r ? r.pk : undefined; }); };
    function todosIdx(x, q, n, comValor) {
      var s = x.objectStore; ativa(s.transaction); var f = consulta(q), ind = x.__i, max = n === undefined || n === null || n === 0 ? Infinity : n >>> 0;
      return enfileirar(s.transaction, novoReq(x, s.transaction), function () { return dosIdx(ind, f).slice(0, max).map(function (r) { return comValor ? clonar(r.v) : r.pk; }); });
    }
    IDBIndex.prototype.getAll = function (q, n) { return todosIdx(this, q, n, true); };
    IDBIndex.prototype.getAllKeys = function (q, n) { return todosIdx(this, q, n, false); };
    IDBIndex.prototype.count = function (q) { var s = this.objectStore; ativa(s.transaction); var f = consulta(q), ind = this.__i; return enfileirar(s.transaction, novoReq(this, s.transaction), function () { return dosIdx(ind, f).length; }); };

    // ---- cursores ----
    function abrirCursor(fonte, tx, f, dir, soChaves, itens, ehIdx) {
      dir = dir === undefined ? 'next' : String(dir);
      if (['next', 'nextunique', 'prev', 'prevunique'].indexOf(dir) < 0) throw new TypeError("The provided value '" + dir + "' is not a valid enum value of type IDBCursorDirection.");
      ativa(tx);
      var req = novoReq(fonte, tx), l = ehIdx ? fonte.__i.loja : fonte.__l;
      return enfileirar(tx, req, function () {
        var lst = itens(f), unico = dir.indexOf('unique') >= 0, atras = dir.indexOf('prev') === 0;
        if (unico) lst = lst.filter(function (e, i) { return i === 0 || cmpK(e.k, lst[i - 1].k) !== 0; });
        if (atras) lst = lst.slice().reverse();
        var c = Object.create(soChaves ? IDBCursor.prototype : IDBCursorWithValue.prototype);
        c.source = fonte; c.direction = dir; c.key = undefined; c.primaryKey = undefined; if (!soChaves) c.value = undefined; c.request = req;
        oculto(c, '__lst', lst); oculto(c, '__i', -1); oculto(c, '__ok', false); oculto(c, '__tx', tx); oculto(c, '__l', l); oculto(c, '__atras', atras); oculto(c, '__soChaves', soChaves); oculto(c, '__ehIdx', ehIdx);
        return mover(c, 1, undefined, undefined);
      });
    }
    function mover(c, passos, ate, ateP) {
      var lst = c.__lst, i = c.__i;
      for (;;) {
        i++;
        if (i >= lst.length) { c.__i = lst.length; c.__ok = false; return null; }
        var e = lst[i], rec = null;
        var j = busca(c.__l.registros, e.pk); if (j < 0) continue; rec = c.__l.registros[j];
        if (ate !== undefined) { var cm = cmpK(e.k, ate); if (c.__atras ? cm > 0 : cm < 0) continue; if (ateP !== undefined) { var cp = cmpK(e.pk, ateP); if (cm === 0 && (c.__atras ? cp > 0 : cp < 0)) continue; } }
        if (--passos > 0) continue;
        c.__i = i; c.__ok = true; c.key = e.k; c.primaryKey = e.pk; if (!c.__soChaves) c.value = clonar(rec.v);
        return c;
      }
    }
    function seguir(c, passos, ate, ateP) {
      ativa(c.__tx); if (!c.__ok) throw ex('The cursor is being iterated or has iterated past its end.', 'InvalidStateError');
      c.__ok = false; c.request.readyState = 'pending';
      enfileirar(c.__tx, c.request, function () { return mover(c, passos, ate, ateP); });
    }
    IDBCursor.prototype.continue = function (k) {
      if (k !== undefined) { chaveOuErro(k); var c = cmpK(k, this.key); if (this.__atras ? c >= 0 : c <= 0) throw ex('The parameter is less than or equal to this cursor\'s position.', 'DataError'); }
      seguir(this, 1, k, undefined);
    };
    IDBCursor.prototype.continuePrimaryKey = function (k, p) { chaveOuErro(k); chaveOuErro(p); seguir(this, 1, k, p); };
    IDBCursor.prototype.advance = function (n) { n = n >>> 0; if (!n) throw new TypeError("Failed to execute 'advance' on 'IDBCursor': A count argument with value 0 (zero) was supplied, must be greater than 0."); seguir(this, n, undefined, undefined); };
    function lojaDoCursor(c) { return c.__ehIdx ? c.source.objectStore : c.source; }
    IDBCursor.prototype.update = function (v) {
      var tx = this.__tx; ativa(tx); if (tx.mode === 'readonly') throw ex('The transaction is read-only.', 'ReadOnlyError');
      if (!this.__ok) throw ex('The cursor is being iterated or has iterated past its end.', 'InvalidStateError');
      if (this.__soChaves) throw ex('The cursor is a key cursor.', 'InvalidStateError');
      return gravar(lojaDoCursor(this), v, this.primaryKey, false, true);
    };
    IDBCursor.prototype.delete = function () {
      var tx = this.__tx; ativa(tx); if (tx.mode === 'readonly') throw ex('The transaction is read-only.', 'ReadOnlyError');
      if (!this.__ok) throw ex('The cursor is being iterated or has iterated past its end.', 'InvalidStateError');
      var s = lojaDoCursor(this); return s.delete(this.primaryKey);
    };
    IDBObjectStore.prototype.openCursor = function (q, dir) { var l = this.__l; return abrirCursor(this, this.transaction, consulta(q), dir, false, function (f) { return dosRegistros(l, f).map(function (r) { return { k: r.k, pk: r.k }; }); }, false); };
    IDBObjectStore.prototype.openKeyCursor = function (q, dir) { var l = this.__l; return abrirCursor(this, this.transaction, consulta(q), dir, true, function (f) { return dosRegistros(l, f).map(function (r) { return { k: r.k, pk: r.k }; }); }, false); };
    IDBIndex.prototype.openCursor = function (q, dir) { var ind = this.__i; return abrirCursor(this, this.objectStore.transaction, consulta(q), dir, false, function (f) { return dosIdx(ind, f).map(function (r) { return { k: r.k, pk: r.pk }; }); }, true); };
    IDBIndex.prototype.openKeyCursor = function (q, dir) { var ind = this.__i; return abrirCursor(this, this.objectStore.transaction, consulta(q), dir, true, function (f) { return dosIdx(ind, f).map(function (r) { return { k: r.k, pk: r.pk }; }); }, true); };

    // ---- banco ----
    function novoDB(b) {
      var d = Object.create(IDBDatabase.prototype);
      d.name = b.nome; d.onabort = null; d.onclose = null; d.onerror = null; d.onversionchange = null;
      oculto(d, '__banco', b); oculto(d, '__fechado', false); oculto(d, '__vt', null);
      Object.defineProperty(d, 'version', { get: function () { return b.versao; }, enumerable: true });
      Object.defineProperty(d, 'objectStoreNames', { get: function () { return lista(b.ordem); }, enumerable: true });
      return d;
    }
    IDBDatabase.prototype.close = function () { this.__fechado = true; };
    IDBDatabase.prototype.createObjectStore = function (n, opc) {
      var vt = this.__vt; if (!vt || vt.__fim) throw ex('The database is not running a version change transaction.', 'InvalidStateError');
      n = String(n); var b = this.__banco; opc = opc || {};
      if (b.lojas[n]) throw ex('A store with the specified name already exists.', 'ConstraintError');
      var kp = opc.keyPath === undefined || opc.keyPath === null ? null : opc.keyPath;
      if (kp !== null && !caminhoValido(kp)) throw ex('The keyPath option is not a valid key path.', 'SyntaxError');
      if (opc.autoIncrement && (kp === '' || Array.isArray(kp))) throw ex('The autoIncrement option was set but the keyPath option was empty or an array.', 'InvalidAccessError');
      b.lojas[n] = { nome: n, keyPath: kp, autoIncrement: !!opc.autoIncrement, registros: [], indices: Object.create(null), ordemInd: [], prox: 1 }; b.ordem.push(n);
      vt.__desfazer.push(function () { delete b.lojas[n]; b.ordem.splice(b.ordem.indexOf(n), 1); });
      return vt.objectStore(n);
    };
    IDBDatabase.prototype.deleteObjectStore = function (n) {
      var vt = this.__vt; if (!vt || vt.__fim) throw ex('The database is not running a version change transaction.', 'InvalidStateError');
      n = String(n); var b = this.__banco, l = b.lojas[n]; if (!l) throw ex('The specified object store was not found.', 'NotFoundError');
      var pos = b.ordem.indexOf(n); delete b.lojas[n]; b.ordem.splice(pos, 1); delete vt.__lojas[n];
      vt.__desfazer.push(function () { b.lojas[n] = l; b.ordem.splice(pos, 0, n); });
    };
    IDBDatabase.prototype.transaction = function (nomes, modo) {
      if (this.__fechado) throw ex('The database connection is closing.', 'InvalidStateError');
      if (this.__vt && !this.__vt.__fim) throw ex('A version change transaction is running.', 'InvalidStateError');
      var b = this.__banco; nomes = Array.isArray(nomes) ? nomes.map(String) : [String(nomes)];
      if (!nomes.length) throw ex('The storeNames parameter is empty.', 'InvalidAccessError');
      nomes.forEach(function (n) { if (!b.lojas[n]) throw ex('One of the specified object stores was not found.', 'NotFoundError'); });
      modo = modo === undefined ? 'readonly' : String(modo);
      if (modo !== 'readonly' && modo !== 'readwrite') throw new TypeError("Failed to execute 'transaction' on 'IDBDatabase': The provided value '" + modo + "' is not a valid enum value of type IDBTransactionMode.");
      return novaTx(this, nomes, modo);
    };

    // ---- fábrica ----
    var fabrica = Object.create(IDBFactory.prototype);
    fabrica.open = function (nome, versao) {
      if (arguments.length < 1) throw new TypeError("Failed to execute 'open' on 'IDBFactory': 1 argument required, but only 0 present.");
      nome = String(nome);
      if (versao !== undefined) { versao = Number(versao); if (!(versao >= 1) || versao > 9007199254740991) throw new TypeError("Failed to execute 'open' on 'IDBFactory': The version provided must not be 0."); versao = Math.floor(versao); }
      var req = novoReq(null, null, IDBOpenDBRequest.prototype); req.onupgradeneeded = null; req.onblocked = null;
      depois(function () {
        var b = bancos[nome], antiga = b ? b.versao : 0, ver = versao === undefined ? (b ? b.versao : 1) : versao;
        if (ver < antiga) { req.readyState = 'done'; req.error = ex('The requested version (' + ver + ') is less than the existing version (' + antiga + ').', 'VersionError'); emitir(req, 'error', true, true); return; }
        var novo = !b; if (!b) b = bancos[nome] = { nome: nome, versao: 0, lojas: Object.create(null), ordem: [] };
        var db = novoDB(b); req.result = db;
        if (antiga < ver) {
          b.versao = ver;
          var vt = novaTx(db, b.ordem, 'versionchange'); db.__vt = vt; req.transaction = vt;
          vt.__aoCompletar = function () { db.__vt = null; req.transaction = null; req.readyState = 'done'; req.result = db; emitir(req, 'success', false, false); };
          vt.__aoAbortar = function () {
            db.__vt = null; b.versao = antiga; if (novo && bancos[nome] === b) delete bancos[nome];
            req.transaction = null; req.readyState = 'done'; req.result = undefined; req.error = ex('The upgrade transaction was aborted.', 'AbortError'); emitir(req, 'error', true, true);
          };
          emitir(req, 'upgradeneeded', false, false, { oldVersion: antiga, newVersion: ver });
        } else { req.readyState = 'done'; emitir(req, 'success', false, false); }
      });
      return req;
    };
    fabrica.deleteDatabase = function (nome) {
      if (arguments.length < 1) throw new TypeError("Failed to execute 'deleteDatabase' on 'IDBFactory': 1 argument required, but only 0 present.");
      nome = String(nome); var req = novoReq(null, null, IDBOpenDBRequest.prototype); req.onblocked = null;
      depois(function () { var b = bancos[nome], antiga = b ? b.versao : 0; delete bancos[nome]; req.readyState = 'done'; req.result = undefined; emitir(req, 'success', false, false, { oldVersion: antiga, newVersion: null }); });
      return req;
    };
    fabrica.databases = function () { return Promise.resolve(Object.keys(bancos).map(function (n) { return { name: n, version: bancos[n].versao }; })); };
    fabrica.cmp = function (a, b) { if (arguments.length < 2) throw new TypeError("Failed to execute 'cmp' on 'IDBFactory': 2 arguments required."); chaveOuErro(a); chaveOuErro(b); return cmpK(a, b); };

    forca(G, 'indexedDB', fabrica);
    var expor = { IDBFactory: IDBFactory, IDBDatabase: IDBDatabase, IDBObjectStore: IDBObjectStore, IDBTransaction: IDBTransaction, IDBRequest: IDBRequest, IDBOpenDBRequest: IDBOpenDBRequest, IDBKeyRange: IDBKeyRange, IDBCursor: IDBCursor, IDBCursorWithValue: IDBCursorWithValue, IDBIndex: IDBIndex };
    Object.keys(expor).forEach(function (k) { forca(G, k, expor[k]); });
  })();

  // ---------- interfaces e membros que o navegador tem e faltavam (rodada 13) ----------
  // O claude.ai quebrava com "ReferenceError: Can't find variable: History" e "navigator.serviceWorker.getRegistrations":
  // código de site cita essas classes e objetos sem checar, porque o Safari sempre os tem.
  (function () {
    function ilegal() { throw new TypeError('Illegal constructor'); }
    function classe(nome, teste) {
      if (G[nome] !== undefined) return;
      var C = function () { ilegal(); };
      Object.defineProperty(C, 'name', { value: nome });
      if (teste) { try { Object.defineProperty(C, Symbol.hasInstance, { value: function (x) { try { return !!x && teste(x); } catch (e) { return false; } } }); } catch (e) {} }
      forca(G, nome, C);
    }
    function igualA(f) { return function (x) { return x === f(); }; }
    var doc = G.document, nav = G.navigator;

    // History: os métodos passam para History.prototype (quem remenda `History.prototype.pushState` passa a valer) e o
    // objeto `history` herda deles. `state`, `length` e `scrollRestoration` continuam no próprio objeto.
    if (G.History === undefined && G.history) {
      var H = function History() { ilegal(); };
      ['pushState', 'replaceState', 'back', 'forward', 'go'].forEach(function (k) {
        var f = G.history[k];
        if (typeof f === 'function') {
          Object.defineProperty(H.prototype, k, { value: function () { return f.apply(G.history, arguments); }, writable: true, configurable: true, enumerable: true });
          try { delete G.history[k]; } catch (e) {}
        }
      });
      try { Object.setPrototypeOf(G.history, H.prototype); } catch (e) {}
      forca(G, 'History', H);
    }
    classe('Location', igualA(function () { return G.location; }));
    classe('Navigator', igualA(function () { return G.navigator; }));
    classe('Screen', igualA(function () { return G.screen; }));
    classe('Window', function (x) { return x === G || x === G.window || x === G.self; });
    classe('HTMLDocument', function (x) { return x.nodeType === 9; });
    classe('XMLDocument', function () { return false; });
    classe('DocumentType', function (x) { return x.nodeType === 10; });
    classe('VisualViewport', igualA(function () { return G.visualViewport; }));
    classe('StorageManager', igualA(function () { return nav && nav.storage; }));
    classe('SpeechSynthesis', igualA(function () { return G.speechSynthesis; }));
    classe('PerformanceTiming', igualA(function () { return G.performance && G.performance.timing; }));
    classe('PerformanceNavigation', igualA(function () { return G.performance && G.performance.navigation; }));
    classe('XMLHttpRequestUpload', function (x) { return !!G.XMLHttpRequest && x instanceof G.EventTarget && x.__upload === true; });
    classe('XMLHttpRequestEventTarget', function (x) { return !!G.XMLHttpRequest && x instanceof G.XMLHttpRequest; });
    classe('CanvasRenderingContext2D', function (x) { return !!x.canvas && typeof x.fillRect === 'function'; });
    var etiqueta = function (tags) { return function (x) { return !!x.tagName && tags.indexOf(String(x.tagName).toLowerCase()) >= 0; }; };
    var svg = function (tags) { return function (x) { return !!x.tagName && x.namespaceURI === 'http://www.w3.org/2000/svg' && tags.indexOf(String(x.localName || x.tagName).toLowerCase()) >= 0; }; };
    classe('HTMLFrameElement', etiqueta(['frame'])); classe('HTMLFrameSetElement', etiqueta(['frameset'])); classe('HTMLDirectoryElement', etiqueta(['dir'])); classe('HTMLMarqueeElement', etiqueta(['marquee']));
    [['SVGAElement', 'a'], ['SVGCircleElement', 'circle'], ['SVGClipPathElement', 'clippath'], ['SVGDefsElement', 'defs'], ['SVGEllipseElement', 'ellipse'], ['SVGGElement', 'g'],
      ['SVGImageElement', 'image'], ['SVGLineElement', 'line'], ['SVGLinearGradientElement', 'lineargradient'], ['SVGMaskElement', 'mask'], ['SVGPatternElement', 'pattern'],
      ['SVGPolygonElement', 'polygon'], ['SVGPolylineElement', 'polyline'], ['SVGRadialGradientElement', 'radialgradient'], ['SVGRectElement', 'rect'], ['SVGStopElement', 'stop'],
      ['SVGSymbolElement', 'symbol'], ['SVGTextElement', 'text'], ['SVGTSpanElement', 'tspan'], ['SVGUseElement', 'use'], ['SVGForeignObjectElement', 'foreignobject']
    ].forEach(function (p) { classe(p[0], svg([p[1]])); });
    // Interfaces sem construtor que só aparecem em instanceof/typeof (nenhuma tem instância própria aqui).
    ['HTMLAllCollection', 'HTMLFormControlsCollection', 'HTMLOptionsCollection', 'DOMStringList', 'DOMStringMap', 'MutationRecord', 'ResizeObserverEntry', 'IntersectionObserverEntry',
      'PerformanceObserverEntryList', 'CSSImportRule', 'CSSFontFaceRule', 'CSSSupportsRule', 'CSSPageRule', 'CSSNamespaceRule', 'CSSKeyframeRule', 'CSSConditionRule', 'CSSGroupingRule',
      'MediaList', 'TouchList', 'ReadableStreamDefaultController', 'WritableStreamDefaultController', 'TransformStreamDefaultController', 'ServiceWorkerContainer', 'Cache', 'CacheStorage',
      'ImageBitmap', 'CanvasGradient', 'CanvasPattern', 'TextMetrics', 'AudioNode', 'MediaStreamTrack', 'MediaDevices', 'MediaError', 'TimeRanges', 'TextTrack', 'TextTrackCue',
      'Plugin', 'PluginArray', 'MimeType', 'MimeTypeArray', 'BarProp', 'SpeechSynthesisVoice', 'GeolocationPosition', 'GeolocationPositionError', 'FontFaceSet', 'AnimationTimeline',
      'DataTransferItem', 'DataTransferItemList', 'DOMRectList', 'Gamepad', 'ValidityState'].forEach(function (n) { classe(n, null); });
    // Eventos (têm construtor).
    function subEv(nome, padroes) {
      if (G[nome] !== undefined || typeof G.Event !== 'function') return;
      var C = function (t, i) { G.Event.call(this, t, i); for (var k in padroes) if (!(k in this)) this[k] = padroes[k]; };
      C.prototype = Object.create(G.Event.prototype); C.prototype.constructor = C;
      Object.defineProperty(C, 'name', { value: nome }); forca(G, nome, C);
    }
    subEv('TextEvent', { data: '' }); subEv('SecurityPolicyViolationEvent', { blockedURI: '', violatedDirective: '', effectiveDirective: '', originalPolicy: '', disposition: 'enforce', statusCode: 0 });
    subEv('DeviceMotionEvent', { acceleration: null, accelerationIncludingGravity: null, rotationRate: null, interval: 0 }); subEv('DeviceOrientationEvent', { alpha: null, beta: null, gamma: null, absolute: false });
    subEv('GamepadEvent', { gamepad: null }); subEv('FontFaceSetLoadEvent', { fontfaces: [] }); subEv('AnimationPlaybackEvent', { currentTime: null, timelineTime: null });

    // ---- window ----
    def(G, 'frameElement', null); def(G, 'closed', false); def(G, 'screenLeft', 0); def(G, 'screenTop', 0); def(G, 'orientation', 0); def(G, 'webkitURL', G.URL);
    if (G.screen) { def(G.screen, 'availLeft', 0); def(G.screen, 'availTop', 0); }

    // ---- navigator ----
    if (nav) {
      var lista = function (nomeLista) {
        var a = []; Object.defineProperty(a, 'item', { value: function (i) { return a[i] || null; } }); Object.defineProperty(a, 'namedItem', { value: function () { return null; } });
        if (nomeLista === 'plugins') Object.defineProperty(a, 'refresh', { value: function () {} });
        return a;
      };
      def(nav, 'plugins', lista('plugins')); def(nav, 'mimeTypes', lista('mimeTypes')); def(nav, 'javaEnabled', function () { return false; });
      def(nav, 'vendorSub', ''); def(nav, 'productSub', '20030107'); def(nav, 'appName', 'Netscape'); def(nav, 'appCodeName', 'Mozilla'); def(nav, 'standalone', false); def(nav, 'doNotTrack', null);
      def(nav, 'getGamepads', function () { return []; });
      // Service workers: não há registro nenhum e `register` falha como num navegador que o proíbe; assim o código que só
      // quer listar ou limpar registros (getRegistrations) segue em frente em vez de quebrar com TypeError.
      if (nav.serviceWorker === undefined) {
        var sw = new G.EventTarget();
        sw.controller = null; sw.oncontrollerchange = null; sw.onmessage = null; sw.onmessageerror = null; sw.onerror = null;
        sw.ready = new Promise(function () {});
        sw.register = function () { return Promise.reject(erroDom('Service workers are not supported in this browser.', 'SecurityError')); };
        sw.getRegistration = function () { return Promise.resolve(undefined); };
        sw.getRegistrations = function () { return Promise.resolve([]); };
        sw.startMessages = function () {};
        try { Object.defineProperty(G.ServiceWorkerContainer, Symbol.hasInstance, { value: function (x) { return x === sw; } }); } catch (e) {}
        def(nav, 'serviceWorker', sw);
      }
      if (nav.mediaDevices === undefined) {
        var md = new G.EventTarget(); md.ondevicechange = null;
        md.enumerateDevices = function () { return Promise.resolve([]); };
        md.getSupportedConstraints = function () { return {}; };
        md.getUserMedia = function () { return Promise.reject(erroDom('Permission denied', 'NotAllowedError')); };
        md.getDisplayMedia = function () { return Promise.reject(erroDom('Permission denied', 'NotAllowedError')); };
        try { Object.defineProperty(G.MediaDevices, Symbol.hasInstance, { value: function (x) { return x === md; } }); } catch (e) {}
        def(nav, 'mediaDevices', md);
      }
      if (nav.credentials === undefined) {
        def(nav, 'credentials', { get: function () { return Promise.resolve(null); }, store: function (c) { return Promise.resolve(c); }, create: function () { return Promise.reject(erroDom('Credential creation is not supported.', 'NotSupportedError')); }, preventSilentAccess: function () { return Promise.resolve(); } });
      }
      if (nav.mediaSession === undefined) {
        def(nav, 'mediaSession', { metadata: null, playbackState: 'none', setActionHandler: function () {}, setPositionState: function () {}, setCameraActive: function () {}, setMicrophoneActive: function () {} });
      }
    }
  })();

  // ---------- globais do navegador que ainda faltavam (rodada 15) ----------
  // O claude.ai (variante "shell") quebrava logo no começo com "Can't find variable: FontFace" e "Can't find variable: onerror":
  // `onerror`, `onload`... existem como propriedades da janela (valendo null) e `FontFace` é construtor de todo navegador.
  (function () {
    function ilegal() { throw new TypeError('Illegal constructor'); }
    var doc = G.document, nav = G.navigator;

    // ---- manipuladores de evento globais (window.onerror, window.onload...) ----
    ('onabort onafterprint onanimationend onanimationiteration onanimationstart onbeforeprint onbeforeunload onblur oncanplay oncanplaythrough onchange onclick onclose oncontextmenu ondblclick ' +
     'ondevicemotion ondeviceorientation ondrag ondragend ondragenter ondragleave ondragover ondragstart ondrop ondurationchange onemptied onended onerror onfocus onfocusin onfocusout ' +
     'ongotpointercapture onhashchange oninput oninvalid onkeydown onkeypress onkeyup onlanguagechange onload onloadeddata onloadedmetadata onloadstart onlostpointercapture onmessage ' +
     'onmessageerror onmousedown onmouseenter onmouseleave onmousemove onmouseout onmouseover onmouseup onoffline ononline onorientationchange onpagehide onpageshow onpause onplay onplaying ' +
     'onpointercancel onpointerdown onpointerenter onpointerleave onpointermove onpointerout onpointerover onpointerup onpopstate onprogress onratechange onrejectionhandled onreset onresize ' +
     'onscroll onsearch onseeked onseeking onselect onstalled onstorage onsubmit onsuspend ontimeupdate ontoggle ontouchcancel ontouchend ontouchmove ontouchstart ontransitionend ' +
     'onunhandledrejection onunload onvolumechange onwaiting onwheel onselectionchange onbeforeinput onauxclick onsecuritypolicyviolation onslotchange onformdata onwebkitanimationend onwebkittransitionend')
      .split(' ').forEach(function (n) { if (!(n in G)) Object.defineProperty(G, n, { value: null, writable: true, configurable: true, enumerable: true }); });
    if (doc) ('onvisibilitychange onreadystatechange onfullscreenchange onselectionchange onfreeze onresume onpointerlockchange onscroll onclick onkeydown onkeyup onkeypress oninput onchange onfocus onblur onsubmit onload onerror onpaste onbeforeinput').split(' ')
      .forEach(function (n) { if (!(n in doc)) { try { Object.defineProperty(doc, n, { value: null, writable: true, configurable: true, enumerable: true }); } catch (e) {} } });

    // ---- outras propriedades da janela ----
    def(G, 'event', undefined); def(G, 'defaultStatus', ''); def(G, 'external', { AddSearchProvider: function () {}, IsSearchProviderInstalled: function () { return 0; } });
    def(G, 'clientInformation', nav); def(G, 'applicationCache', null); def(G, 'styleMedia', { type: 'screen', matchMedium: function (m) { return G.matchMedia ? G.matchMedia(m).matches : false; } });
    ['menubar', 'toolbar', 'statusbar', 'scrollbars', 'locationbar', 'personalbar'].forEach(function (n) { def(G, n, { visible: true }); });
    def(G, 'find', function () { return false; }); def(G, 'stop', function () {}); def(G, 'captureEvents', function () {}); def(G, 'releaseEvents', function () {});

    // ---- FontFace e document.fonts (conjunto único, com add/delete/has) ----
    // O motor não usa fontes da web; as faces entram como "carregadas" para o código que espera por elas seguir em frente.
    if (G.FontFace === undefined) {
      var FF = function FontFace(familia, origem, d) {
        if (!(this instanceof FontFace)) throw new TypeError("Please use the 'new' operator, this DOM object constructor cannot be called as a function.");
        d = d || {}; var self = this;
        this.family = String(familia); this.style = d.style || 'normal'; this.weight = d.weight || 'normal'; this.stretch = d.stretch || 'normal'; this.unicodeRange = d.unicodeRange || 'U+0-10FFFF';
        this.variant = d.variant || 'normal'; this.featureSettings = d.featureSettings || 'normal'; this.display = d.display || 'auto'; this.status = 'unloaded';
        this.loaded = new Promise(function (res) { self.__res = res; });
        this.__origem = origem;
      };
      FF.prototype.load = function () { this.status = 'loaded'; if (this.__res) { this.__res(this); this.__res = null; } return Promise.resolve(this); };
      def(G, 'FontFace', FF);
    }
    if (doc) {
      var faces = [], ET = G.EventTarget, conj = new ET();
      conj.onloading = null; conj.onloadingdone = null; conj.onloadingerror = null; conj.status = 'loaded'; conj.ready = Promise.resolve(conj);
      conj.add = function (f) { if (faces.indexOf(f) < 0) faces.push(f); return conj; };
      conj['delete'] = function (f) { var i = faces.indexOf(f); if (i < 0) return false; faces.splice(i, 1); return true; };
      conj.clear = function () { faces.length = 0; };
      conj.has = function (f) { return faces.indexOf(f) >= 0; };
      conj.forEach = function (fn, t) { faces.slice().forEach(function (f) { fn.call(t, f, f, conj); }); };
      conj.values = function () { return faces.slice()[Symbol.iterator](); }; conj.keys = conj.values;
      conj.entries = function () { return faces.map(function (f) { return [f, f]; })[Symbol.iterator](); };
      conj[Symbol.iterator] = conj.values;
      Object.defineProperty(conj, 'size', { get: function () { return faces.length; } });
      conj.load = function () { return Promise.resolve(faces.slice()); };
      conj.check = function () { return true; };
      try { Object.defineProperty(G.FontFaceSet, Symbol.hasInstance, { value: function (x) { return x === conj; } }); } catch (e) {}
      try { Object.defineProperty(doc, 'fonts', { value: conj, configurable: true, enumerable: true }); } catch (e) {}
    }

    // ---- document: o que faltava ----
    if (doc) {
      def(doc, 'webkitHidden', false); def(doc, 'webkitVisibilityState', 'visible'); def(doc, 'inputEncoding', 'UTF-8'); def(doc, 'xmlVersion', null); def(doc, 'xmlStandalone', false); def(doc, 'rootElement', null);
      def(doc, 'anchors', []); def(doc, 'applets', []); def(doc, 'embeds', []); def(doc, 'plugins', []);
      if (doc.doctype === undefined) def(doc, 'doctype', { nodeType: 10, nodeName: 'html', name: 'html', publicId: '', systemId: '' });
    }

    // ---- Cache Storage (window.caches) na memória ----
    // Sem service worker o Safari ainda tem `caches`: código que faz caches.open(...) sem checar quebrava com TypeError.
    if (G.caches === undefined && typeof G.Response === 'function') {
      var chave = function (r) { if (typeof r === 'string') { try { return new G.URL(r, G.location.href).href; } catch (e) { return r; } } return (r && r.url) || String(r); };
      var mkCache = function () {
        var e = [], c = {};
        c.put = function (req, res) { var k = chave(req); e = e.filter(function (x) { return x.k !== k; }); e.push({ k: k, r: res.clone ? res.clone() : res }); return Promise.resolve(); };
        c.add = function (req) { return G.fetch(req).then(function (res) { if (!res.ok) throw new TypeError('Request failed'); return c.put(req, res); }); };
        c.addAll = function (reqs) { return Promise.all(Array.prototype.map.call(reqs, c.add)); };
        c.match = function (req) { var k = chave(req), x = e.filter(function (y) { return y.k === k; })[0]; return Promise.resolve(x ? x.r.clone() : undefined); };
        c.matchAll = function (req) { var k = req === undefined ? null : chave(req); return Promise.resolve(e.filter(function (y) { return k === null || y.k === k; }).map(function (y) { return y.r.clone(); })); };
        c['delete'] = function (req) { var k = chave(req), n = e.length; e = e.filter(function (x) { return x.k !== k; }); return Promise.resolve(e.length !== n); };
        c.keys = function () { return Promise.resolve(e.map(function (x) { return new G.Request(x.k); })); };
        return c;
      };
      var guardado = Object.create(null), cs = {};
      cs.open = function (n) { n = String(n); return Promise.resolve(guardado[n] || (guardado[n] = mkCache())); };
      cs.has = function (n) { return Promise.resolve(String(n) in guardado); };
      cs['delete'] = function (n) { n = String(n); var t = n in guardado; delete guardado[n]; return Promise.resolve(t); };
      cs.keys = function () { return Promise.resolve(Object.keys(guardado)); };
      cs.match = function (req) { var ks = Object.keys(guardado), i = 0; function prox() { if (i >= ks.length) return Promise.resolve(undefined); return guardado[ks[i++]].match(req).then(function (r) { return r || prox(); }); } return prox(); };
      try { Object.defineProperty(G.CacheStorage, Symbol.hasInstance, { value: function (x) { return x === cs; } }); } catch (e) {}
      def(G, 'caches', cs);
    }
  })();

  G.__extra = true;
})(this);
"""#
}
