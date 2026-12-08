// Reescrita de sintaxe que o iOS 15 não lê: lookbehind em regex achado depois de ")" e dentro de template.
const vm = require('vm'), fs = require('fs');
const base = fs.readFileSync('teste.js', 'utf8'); eval(base.slice(base.indexOf('function parse(h)'), base.indexOf('function rodar(')));
const ctx = vm.createContext({});
ctx.__parse = h => JSON.stringify(parse(h)); ctx.__erro = () => {}; ctx.__fim = () => {}; ctx.__acordar = () => {}; ctx.__aviso = () => {}; ctx.__pedir = () => {};
ctx.__pagina = { href: 'https://s.com/', protocolo: 'https:', host: 's.com', agente: 'UA', plataforma: 'iPhone', toque: true, largura: 375, altura: 812, escala: 2, escuro: false };
for (const f of ['moderno.js', 'ambiente.js']) vm.runInContext(fs.readFileSync(f, 'utf8'), ctx);
let falhas = 0; const ok = (c, m) => { if (!c) { falhas++; console.log('FALHOU:', m); } else console.log('ok:', m); };
const mod = ctx.__modernizar;
if (typeof mod !== 'function') { console.log('FALHOU: __modernizar não exposto'); process.exit(1); }
const roda = (src) => { const n = mod(src); return vm.runInContext('(function(){var __r=[];' + n + ';return __r})()', ctx); };
ok(mod('if(1)/(?<=a)b/.test("ab")').indexOf('__rx(') >= 0 && JSON.stringify(roda('if(1)/(?<=a)b/.test("ab")&&__r.push("depois-de-parenteses")')) === '["depois-de-parenteses"]', 'regex com lookbehind logo depois de ")" é trocado por __rx');
ok(mod('var s=`x${/(?<!a)b/.test("cb")?"t":"f"}y`').indexOf('__rx(') >= 0 && JSON.stringify(roda('var s=`x${/(?<!a)b/.test("cb")?"t":"f"}y`;__r.push(s)')) === '["xty"]', 'regex com lookbehind dentro de ${ } de template é trocado por __rx');
ok(JSON.stringify(roda('var s=`a${`b${/(?<=x)y/.test("xy")}`}`;__r.push(s)')) === '["abtrue"]', 'template dentro de template');
ok(mod('var a=8,b=2,c=2;a/b/c') === 'var a=8,b=2,c=2;a/b/c' && JSON.stringify(roda('var a=8,b=2,c=2;__r.push(a/b/c)')) === '[2]', 'divisão comum não é confundida com regex');
ok(JSON.stringify(roda('var f=(x)=>x/2;__r.push(f(8)/2)')) === '[2]', 'divisão depois de ")" continua divisão');
ok(JSON.stringify(roda('class A{static{A.v=5}}__r.push(A.v)')) === '[5]', 'bloco static continua funcionando');
ok(JSON.stringify(roda('var t=`${(()=>{class B{static{B.w=7}};return B.w})()}`;__r.push(t)')) === '["7"]', 'bloco static dentro de template');
// Regressão do claude.ai (rodada 9): divisão depois de ")" ou "}" com "(?<=" numa string mais adiante virava um regex falso
// e o módulo inteiro falhava com "Unexpected identifier '__rx'".
const parseia = (c) => { try { new vm.Script(c); return true; } catch (e) { return false; } };
const casos = [
  'f(g(1)/2,new RegExp("(?<=a)b"))',
  'var b=(function(){return 4})()/2;var r=new RegExp("(?<!a)b");',
  'var a={x:8},b=(function(){return a})().x/2,r=new RegExp("(?<=x)y"),c=b/2',
  'var n=(4)/2;var s="(?<=a)";var t=`${(2)/1}(?<!b)`;',
];
casos.forEach((c, i) => ok(parseia(mod(c)) && mod(c) === c, 'divisão com lookbehind só em string não vira __rx (caso ' + (i + 1) + ')'));
ok(JSON.stringify(roda('if(1)/(?<=a)b/.test("ab")&&__r.push("if")')) === '["if"]', 'regex logo depois do cabeçalho de if continua trocado');
ok(JSON.stringify(roda('var q=0;while(q<1)/(?<=a)b/.test("ab"),q++;__r.push(q)')) === '[1]', 'regex depois de while (…) também');
ok(JSON.stringify(roda('var x=(2)/1;__r.push(/(?<=a)b/.test("ab"),x)')) === '[true,2]', 'regex literal comum com lookbehind depois de uma divisão');
ok(mod('if(a){b()}/(?<=x)y/.test(z)').indexOf('__rx(') >= 0, 'regex depois de "}" fechado e sem aspas ainda é trocado');
const estr = ctx.__modernizar('if(a){b()}/(?<=x)y/.test(z)', true);
ok(estr.indexOf('__rx(') < 0, 'modo estrito não usa o palpite do "}"');
// Captura de exceções (só no Diagnóstico): catch (e) { vira registro da exceção; o resto do código continua igual.
ok(ctx.__modernizar('try { null.x } catch (e) { }', false, true).indexOf('{__cap(e); }') >= 0 || ctx.__modernizar('try { null.x } catch (e) { }', false, true).indexOf('__cap(e);') >= 0, 'captura: catch (e) { passa a registrar a exceção');
ok(ctx.__modernizar('try {} catch ({ message }) { }', false, true).indexOf('__cap') < 0 && ctx.__modernizar('try {} catch { }', false, true).indexOf('__cap') < 0, 'captura: catch com desestruturação ou sem nome fica como está');
ok(ctx.__modernizar('function f(){ return 1 }', false, false) === 'function f(){ return 1 }', 'sem captura nada muda');
ok(parseia(ctx.__modernizar('var a=(function(){ try { throw 1 } catch (e) { return /(?<=a)b/.test("ab") } })()', false, true)) , 'captura junto com a troca de regex continua gerando código válido');
// Captura: método chamado "catch" (como no Zod) não é um try/catch e não pode ser instrumentado.
ok(ctx.__modernizar('class Z { catch(e) { return e; } } try { a(); } catch (e) { b(); }', false, true).split('__cap(').length - 1 === 1, 'captura: só o catch depois de um try é instrumentado, não o método chamado catch');
ok(ctx.__modernizar('const o = { catch(v) { return v; } }; o.catch(1);', false, true) === 'const o = { catch(v) { return v; } }; o.catch(1);', 'captura: objeto com método catch fica igual');
ok(ctx.__modernizar('try { a(); } finally { c(); } try { a(); }\n catch (err) { x(); }', false, true).indexOf('{ __cap(err);') >= 0 || ctx.__modernizar('try { a(); } finally { c(); } try { a(); }\n catch (err) { x(); }', false, true).indexOf('__cap(err);') >= 0, 'captura: catch em outra linha, logo depois do try, é instrumentado');
console.log(falhas ? 'FALHAS: ' + falhas : 'TUDO OK'); process.exit(falhas ? 1 : 0);
