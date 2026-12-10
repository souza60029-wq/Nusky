# Changelog do Nusky

## Próxima versão (a partir da 0.0.5)

### Rodada 9: por que o claude.ai parou de abrir e o erro do ChatGPT

Os relatórios do claude.ai e do chatgpt.com mostram `Itens desenhados: 0` nos dois. As causas achadas:

- **claude.ai: a reescrita de regex quebrava o módulo inteiro (bug meu da rodada 6).** O erro era
  `Unexpected identifier '__rx'. Expected ')' to end an argument list` em `index-*.js` e `shared-38-*.js`.
  O palpite "depois de `)` ou `}` pode ser regex" olhava o trecho entre a barra e a próxima barra (ou o fim da linha). Numa
  divisão como `f(g(1)/2, new RegExp("(?<=a)b"))` esse trecho contém `(?<=` numa *string* mais adiante, então a divisão
  virava um regex falso e o código saía `f(g(1)__rx("2,new RegExp(...)","")`. Sem o `index-*.js` o app nunca monta (`#root`
  vazio). Reproduzido no Node com o código do app e corrigido:
  - Depois de `)` não há mais palpite. Regex só é aceito logo depois do cabeçalho de `if`/`while`/`for`/`with`
    (a pilha de parênteses sabe quando o `)` fecha um cabeçalho desses).
  - Depois de `}` o palpite ficou, mas só vale se o literal fecha com `/` na mesma linha e não traz aspas no corpo.
  - **Segunda tentativa.** Se mesmo assim o código reescrito não ler, o app tenta de novo no modo estrito (sem o palpite do `}`).
  - Conferido contra 44 arquivos reais com lookbehind (nenhum quebrou) e 8 casos novos em `teste_modernizar.js`.
- **ChatGPT: `undefined is not an object (evaluating 'c.startTime')`.** `performance.getEntriesByType(...)` devolvia sempre `[]`
  e `performance.mark`/`measure` devolviam `undefined`. Agora há uma entrada de navegação (`startTime` 0 e os tempos do
  `PerformanceNavigationTiming`), as entradas `first-paint` e `first-contentful-paint`, `mark`/`measure` que devolvem a entrada
  (com `detail` e opções), `getEntries`, `getEntriesByName`, `performance.timing` completo e um `PerformanceObserver` que entrega
  as entradas existentes (`buffered`) e as marcas novas. *Testado no Node.* **É a causa mais provável do erro, não uma certeza de
  que o ChatGPT vai abrir:** a tela dele depende só de JavaScript (o HTML do servidor não tem texto).
- **Diagnóstico.** Erros de módulo agora trazem linha e coluna (ou o começo da pilha) para o próximo relatório apontar o ponto exato.

*Nada disto foi compilado nem rodou no iPhone.* Os testes de JavaScript (`node rodar-tudo.js`) passam; o Swift só foi revisado.

### Rodada 15: a variante "shell" do claude.ai e uma rede que falha de vez em quando

Este Diagnóstico ainda é do build anterior (não traz as seções novas da rodada 14), mas mostra duas coisas novas:

- **claude.ai passou a servir outra variante da página** (`data-document-variant="shell"`, 476 KB em vez de 2,8 MB, CSS dentro de
  `template#core-sheets`). Ela quebra logo nos scripts do começo com `Can't find variable: FontFace` (duas vezes) e
  `Can't find variable: onerror`; o módulo de entrada (`shared-960`) morre com "Right side of assignment cannot be destructured" e os
  outros 15 módulos ficam em "baixando/lendo" para sempre, então o app nem começa. Também aparece `undefined is not an object
  (evaluating 'z.falls')` num script do começo, provavelmente consequência do `FontFace` que faltou.
- **ChatGPT:** desta vez os 32 módulos nem terminaram de carregar: um pedido (`399565...js`) ficou sem resposta e `document.readyState`
  seguiu em `loading`. Nas rodadas anteriores todos carregavam, então é rede móvel instável, e o Nusky desistia no primeiro erro.

O que mudou:

- **Rede com nova tentativa** (`JSRodador.swift`). Um `GET` que falha por motivo passageiro (tempo esgotado, conexão perdida, não achou
  o servidor, falha de TLS) agora é tentado de novo até 2 vezes (15 s cada) antes de entregar o erro ao JavaScript. Um módulo que falha
  uma vez derruba o app inteiro.
- **`FontFace`** (construtor com `load()`, `loaded`, `status` e os campos de descritor) e **`document.fonts` persistente**: antes cada
  acesso devolvia um objeto novo e sem `add`/`delete`/`has`; agora é um conjunto único (`add`, `delete`, `clear`, `has`, `size`,
  `forEach`, iteração, `ready`, `load`, `check`, `status`, eventos). As fontes da web não são usadas pelo motor: entram como carregadas.
- **Os 120 manipuladores globais** (`onerror`, `onload`, `onmessage`, `onpopstate`, `onresize`...) existem em `window` valendo `null`, e
  alguns em `document`. Antes `onerror` sozinho dava ReferenceError.
- **Cache Storage** (`window.caches`) na memória: `open`, `has`, `delete`, `keys`, `match`, e no `Cache` `put`, `add`, `addAll`, `match`,
  `matchAll`, `delete`, `keys`.
- Mais propriedades de `window` (`event`, `external`, `clientInformation`, `styleMedia`, `menubar`..., `find`, `stop`) e de `document`
  (`doctype`, `anchors`, `embeds`, `plugins`, `webkitHidden`...). 3 testes novos.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa. Mexeram em Swift: `JSRodador.swift` (nova tentativa de
rede) e `AmbienteJSExtra.swift` (JavaScript).

### Rodada 14: o claude.ai já desenha tela; o erro que o derruba aparece no relatório; ChatGPT ainda não monta

O Diagnóstico depois da rodada 13 trouxe progresso e novas pistas:

- **claude.ai desenha interface de verdade.** O relatório lista o banner "Configurações de cookies" (Personalizar / Rejeitar / Aceitar)
  e, abaixo dele, ainda a página "This page ran into a problem" (agora com o texto "Reload to continue", sem culpar o aparelho). O
  `History`, o `serviceWorker` e o i18n não aparecem mais entre os erros. O que sobrou de exceção capturada foi **`TypeError: Attempted to
  assign to readonly property`** (função `rX`), e logo depois vêm as mensagens `DetermineComponentFrameRoot` do React, que ele só
  gera quando está montando a pilha de componentes de um erro que acabou de capturar: é esse erro que derruba a tela. A varredura
  de propriedades somente leitura do ambiente não achou nada suspeito (as que existem também são somente leitura no navegador), então
  é preciso ver o código. Há também um pedido que nunca respondeu (`GET https://s-cdn.anthropic.com/s.js`) e um temporizador
  `file_failed` armado; ainda não se sabe se têm relação.
- **ChatGPT.** O HTML mostra o boot: o script de módulo termina com `window.__reactRouterRouteModules = {...}; import("/cdn/assets/startup-v2/
  optimized/assets/685809.5cb883c6a6.js")` (o arquivo de entrada) e os dados chegam por `__reactRouterContext.streamController.enqueue`.
  Os 35 módulos carregam e rodam, mas o React não monta e nenhum pedido de dados é feito. O único erro capturado perto do início é o
  mesmo `readonly property` (função `Gk2I`). Um temporizador `function o(){!c&&m()&&(window.clearTimeout(g),q())}` aguarda uma condição `m()`.

O que mudou (tudo de Diagnóstico, para o próximo relatório trazer a causa):

- Cada exceção capturada agora traz **arquivo:linha:coluna** (quando o motor informa) e **o trecho do código ao redor**, e o relatório
  procura **a definição da função do topo da pilha** (`rX`, `Gk2I`...) nos módulos baixados, ignorando o ruído do React.
- Busca de código nos módulos com contexto próprio: `clearTimeout(g),q())` (o gate do ChatGPT, com 1100 caracteres antes),
  `hydrateRoot`, `file_failed` e `History.`.
- Pedidos sem resposta mostram **há quanto tempo esperam** e módulos com erro mostram **o erro**.
- Teste novo (`teste_compat2.js`) cobre o trecho e a procura de definição.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa. Só `AmbienteJS.swift` mudou nesta rodada (JavaScript do relatório).

### Rodada 13: o crash do claude.ai achado (e corrigido); ChatGPT ainda sem causa

O Diagnóstico da rodada 12 deu as duas coisas que faltavam:

- **O experimento do User-Agent mostrou que a mensagem antiga mentia.** Com o iOS 18 a página de erro do claude.ai mudou de "Your
  device's software is out of date" para "Reload to continue. If it keeps happening, check status.anthropic.com". Ou seja, o app
  atribuía a falha ao aparelho (versão abaixo do piso) e, sem isso, o que sobra é um erro de verdade. As exceções capturadas dizem qual:
  - `ReferenceError: Can't find variable: History` (a classe `History` não existia no ambiente);
  - `TypeError: undefined is not an object (evaluating 'navigator.serviceWorker.getRegistrations')`.
  O resto da lista (`#460`, `#321`, `DetermineComponentFrameRoot`, `[object Promise]`) é ruído normal do React.
- **ChatGPT:** as exceções capturadas são só ruído (valores que o Zod passa a um método chamado `catch`, comparadores de `sort`) e
  `Attempted to assign to readonly property`. O React segue sem montar. A causa **continua desconhecida**.

O que mudou:

- **`History` e mais 100 interfaces.** Existem agora `History` (os métodos `pushState`... ficam em `History.prototype` e o `history`
  herda dela), `Location`, `Navigator`, `Screen`, `Window`, `HTMLDocument`, `DocumentType`, as interfaces de elementos SVG e HTML que
  faltavam, as regras CSS (`CSSImportRule`...), listas (`DOMStringList`, `PluginArray`...), controladores de stream, `Cache`,
  `CacheStorage`, eventos como `TextEvent` e `GamepadEvent`, e mais. As que o código cria com `new` (`AudioContext`,
  `MediaRecorder`, `FontFace`, `Path2D`...) ficam de fora de propósito, para a detecção de recurso do site continuar dizendo "não tem".
- **`navigator.serviceWorker`** (sem registro algum; `register` falha com `SecurityError`; `getRegistrations()` devolve `[]`),
  **`navigator.mediaDevices`** (`enumerateDevices` vazio; `getUserMedia` falha com `NotAllowedError`), **`navigator.credentials`**,
  **`navigator.mediaSession`**, `plugins`, `mimeTypes`, `javaEnabled`, `productSub`, `appName` e mais.
- **API de histórico de verdade.** `history` era só um conjunto de funções vazias: `pushState` não fazia nada, `history.state` ficava
  `null` e `location` nunca mudava, o que atinge todo app de página única (o ChatGPT usa React Router). Agora `pushState` e
  `replaceState` mudam `location`, `document.URL` e a base dos pedidos relativos, guardam o estado (clonado), recusam outra origem com
  `SecurityError` e objetos não clonáveis com `DataCloneError`; `back`, `forward` e `go` disparam `popstate` depois; trocar
  `location.hash` cria uma entrada e dispara `hashchange`; `length` e `scrollRestoration` funcionam. 1 teste com a sequência completa.
- **`location.pathname/search/host/...` aceitam atribuição** (não fazem nada, em vez de lançar `TypeError` em modo estrito).
- **Diagnóstico menos ruidoso:** a captura de exceções só instrumenta o `catch` que vem logo depois do bloco de um `try` (métodos
  chamados `catch`, como no Zod, ficavam de fora do critério antes e entravam na lista como se fossem erros).
- **Diagnóstico: código.** Além dos módulos que o lado nativo guarda, o relatório agora guarda o texto de cada módulo (só no Diagnóstico)
  e imprime trechos de `hydrateRoot(`, `__reactRouterContext`, `History.` e `getRegistrations`, e também trechos do próprio HTML
  (`import("`, `__reactRouterRouteModules` e `Hydratio`): é o código de boot do ChatGPT, onde está a explicação de o React não montar.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa. Mexeram em Swift: `AmbienteJS.swift`, `AmbienteJSExtra.swift`
e `Diagnostico.swift` (JavaScript e string de busca no HTML).

### Rodada 12: claude.ai sem erro nenhum e mesmo assim a página de erro; ChatGPT sem nenhum pedido de dados

O diagnóstico depois da rodada 11 mostrou:

- **claude.ai:** `Erros: 0`, os pedidos de dados deram 200 (tradução, `edge-api/bootstrap`, `client-health/check`) e o React montou no
  `#root` (chave `__reactContainer$`). Mesmo assim a tela é a página de erro do próprio app ("This page ran into a problem / Your
  device's software is out of date"), que é React renderizando, não o aviso estático escondido. O app engole a exceção (nada em
  `console.error`, nenhuma rejeição visível). A causa **ainda não está provada**. Duas explicações em pé: (a) o app lança uma exceção
  de render por falta de alguma API; (b) o app compara o aparelho com o piso que ele mesmo declara (`data-browser-floor`: Safari e iOS
  18) e mostra a página de propósito para um iOS 15.
- **ChatGPT:** 36 módulos concluídos, **0 pedidos de dados** e nenhuma chave `__react` no documento: o React nunca chegou a montar
  (nenhum `hydrateRoot`), embora o roteador (`__reactRouterVersion`) e o Statsig tenham carregado. O visibilityState, o foco e o
  `readyState` estão normais, então não é a condição de visibilidade.

O que mudou, em ordem de quanto ajuda a achar a causa:

- **Experimento de User-Agent:** `claude.ai` e `chatgpt.com` passaram a se apresentar como iPhone com iOS 18.1 / Safari 18.1 (campo
  `agente` do perfil; vale para a página, o CSS, o `fetch` e o `navigator.userAgent`). Se a hipótese (b) estiver certa, a página de erro
  do Claude some. É só uma linha de JSON no perfil: se piorar, tire.
- **Diagnóstico: exceções engolidas.** No Diagnóstico (nunca no uso normal), os arquivos que têm React ou roteador
  (`getDerivedStateFromError`, `componentDidCatch`, `__reactRouter`) são reescritos para que cada `catch (e) {` registre a
  exceção. O relatório mostra até 40 mensagens distintas, com o começo da pilha: é onde aparece o erro por trás da página de erro.
  `catch ({ message })` e `catch {` ficam como estão. Testado: o código reescrito se comporta igual.
- **Diagnóstico: trechos de código.** O relatório procura "software is out of date", `data-chunk-error`, `__reactRouterContext` e
  `hydrateRoot` nos scripts baixados e imprime o código ao redor (420 caracteres antes e 220 depois): é a forma de ler a regra que o
  site usa para decidir. No Diagnóstico os scripts grandes também deixam de ser descartados da memória depois de rodar.
- **Diagnóstico: `import()` rejeitado** aparece em "Erros" (até 15), e as respostas de dados mostram o começo do corpo (160
  caracteres), para ver, por exemplo, o que o `client-health/check` do Claude devolveu.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa. Mexeram em Swift: `JSRodador.swift` (flag, busca de
código), `Diagnostico.swift` e `PerfisDeSite.swift` (dois `agente`).

### Rodada 11: o teto de pedidos que derrubava o claude.ai, e `fetch`/`Blob` de verdade

O diagnóstico depois da rodada 10 trouxe a causa do claude.ai: 15 erros `pedido falhou (pedido bloqueado)` em peças que o app
precisa (`shared-*.js`, `vendor-*.js` e folhas de estilo). Foram 135 pedidos; o teto do boot era 120, e 135 − 120 = 15. O
contador (`relatorio.requisicoes`) é cumulativo; ao passar do teto o Nusky respondia "pedido bloqueado", o carregador de peças
do claude.ai marcava erro (`data-chunk-error`) e o app mostrava "This page ran into a problem".

- **Tetos de pedidos: boot 120 → 600 e modo vivo 520 → 1800** (`JSRodador.swift`). O i18n de 3 MB da rodada 10 já estava certo
  (o erro de "resposta grande demais" sumiu do relatório); este era o próximo bloqueio atrás dele.
- **ChatGPT: sem erro, sem pedido pendente, tela vazia.** O relatório de pendências mostrou 36 módulos concluídos, 0 pedidos
  sem resposta e 10 temporizadores na fila, então o app não está esperando rede. Testei no Node o padrão de dados em stream do
  React Router (`ReadableStream` → `TextEncoderStream` → `TextDecoderStream` → `TransformStream`, leitor que espera antes de os
  dados chegarem, `tee`, `for await`): tudo funciona. **Continua sem causa provada.** O relatório de pendências agora também mostra:
  o código de cada temporizador pendente e em quantos ms dispara, a lista de pedidos de dados (sem script, estilo, fonte e
  imagem) com o status, se o React chegou a montar (chaves `__react...` no documento e no `#root`), variáveis globais do framework
  e o `readyState`. Com isso o próximo relatório diz se o app buscou dados (ou não) e o que ele aguarda.
- **`Response` com stream.** `new Response(stream)` agora funciona (`text()`, `json()`, `arrayBuffer()`, `blob()` leem o stream);
  `response.body` é sempre um stream (ou `null` sem corpo); `clone()` usa `tee`; `Response.json` põe `content-type`;
  `formData()` lê `application/x-www-form-urlencoded`; novos `bytes()` e `Response.redirect`. Antes `new Response(stream).text()` devolvia `[object Object]`.
- **`Blob` guarda bytes** (antes só texto, o que estragava dados binários e dava `size` errado): `size` em bytes, `arrayBuffer()`
  fiel, `slice` com índices negativos e tipo, `stream()`, `bytes()`, blobs dentro de blobs. `File` é uma classe própria (nome e
  `lastModified`) que continua sendo `Blob`.
- **`FormData`:** `getAll`, `forEach`, `keys`, `values`, iteração com `for...of`, nome de arquivo no `append`, e `set` mantém a posição.
- **`Request`:** `arrayBuffer()` e `blob()`.
- *Limite que continua:* respostas binárias de rede chegam do lado nativo como texto UTF-8, então um `fetch` de imagem ou WASM
  ainda vem alterado. Corrigir pede mexer na ponte nativa (base64) e não foi feito aqui.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa (36 testes novos em `teste_compat2.js`).

### Rodada 10: o motivo da página de erro do claude.ai, mais compatibilidade e um relatório de "pendências"

O diagnóstico depois da rodada 9b mostrou o claude.ai montando e caindo na página de erro do próprio app ("This page ran into a
problem"). O relatório novo trouxe a causa: `pedido falhou (resposta grande demais): GET https://claude.ai/i18n/s/pt-BR.json`
(e o `/i18n/pt-BR.json` de reserva).

- **Limite de resposta subiu de 3 MB para 16 MB** (`maximoBytesResposta`, em `JSRodador.swift`). O arquivo de idioma do
  claude.ai (pt-BR, a língua do aparelho) passa de 3 MB, então o app ficava sem tradução e mostrava a página de erro. **É a
  correção mais bem fundamentada desta rodada**, mas o app pode ter outros problemas atrás deste.
- **Relatório de pendências.** O ChatGPT segue em branco com `Erros: 0` e nenhum pedido falho, então não há erro para ler. Agora
  o Diagnóstico termina com "PENDÊNCIAS": pedidos de rede sem resposta (método e endereço), módulos que não concluíram (e em que
  estado) e temporizadores na fila. Se algo ficou esperando para sempre, aparece ali. **Não há correção provada para o
  ChatGPT nesta rodada**: o que mudou nele (`hidden`, `performance`, `indexedDB`, `navigator.locks`) são os problemas reais que
  encontrei, não uma prova de que a tela passa a montar.
- **IndexedDB de verdade, na memória.** `indexedDB` deixou de falhar sempre: bancos, versões e `upgradeneeded`, lojas (chave
  na linha ou fora, `autoIncrement`), índices (únicos e `multiEntry`), cursores (`next`/`prev`/`unique`, `advance`, `update`,
  `delete`), `IDBKeyRange`, ordem de chaves da especificação, transações com `complete`/`abort` e desfazer ao abortar, erros
  com os nomes certos, `databases()`, `deleteDatabase`, `cmp`. Os dados valem só enquanto a página está aberta (nada vai para
  o disco). 31 testes em `teste_compat2.js`.
- **Eventos que faltavam:** `ClipboardEvent`, `DragEvent`, `TransitionEvent`, `AnimationEvent`, `ProgressEvent`,
  `BeforeUnloadEvent`, `PageTransitionEvent`, `CompositionEvent`, `SubmitEvent`, `FormDataEvent`, `CloseEvent`,
  `MediaQueryListEvent`, `ToggleEvent`, `IDBVersionChangeEvent` e `Touch`.
- **Elementos:** `tabIndex`, `lang`, `dir`, `inert`, `draggable`, `translate`, `spellcheck`, `contentEditable`,
  `isContentEditable`, `inputMode`, `enterKeyHint`, `autocapitalize`, `accessKey`, `nonce`, `slot`, `offsetTop`, `offsetLeft`,
  `outerText`, `scrollIntoViewIfNeeded`, o reflexo ARIA (`ariaLabel`...) e `shadowRoot` valendo `null` (e não `undefined`)
  quando não há raiz.
- **Documento:** `document.implementation.createHTMLDocument` (usado por sanitizadores como o DOMPurify e por renderizadores
  de markdown), `elementsFromPoint`, `caretRangeFromPoint`, `queryCommandSupported`, `designMode`, `fullscreenElement` e afins.
- **`URL.createObjectURL` / `revokeObjectURL`** (e `fetch` de `blob:`), `navigator.clipboard.read/write`, `ClipboardItem`,
  `DOMMatrix` 2D, `DOMPoint`, `StaticRange`, `CountQueuingStrategy`, `ByteLengthQueuingStrategy`.
- **Classes que só aparecem em `instanceof`:** `Storage`, `Performance` e as `Performance*Timing`, `CharacterData`, `Attr`,
  `ShadowRoot`, `ReadableStreamDefaultReader`, `Clipboard`, `Permissions`, `LockManager` e outras.
- `abort()` de transação IndexedDB dispara o evento depois (como no navegador), para dar tempo de registrar o `onabort`.

*Nada disto foi compilado nem rodou no iPhone.* `node rodar-tudo.js` passa; os arquivos Swift (`JSRodador.swift`,
`Diagnostico.swift`) só foram revisados.

### Rodada 9b: os diagnósticos depois da rodada 9 (0 erros nos dois sites, mas nada na tela)

Com a rodada 9, o erro do `__rx` e o do `c.startTime` sumiram (`Erros: 0` no claude.ai e no ChatGPT). O claude.ai passou a
mostrar a mensagem "This page ran into a problem / Your device's software is out of date" e o ChatGPT segue em branco.

- **O motor ignorava o atributo `hidden`.** Nenhuma regra do motor tratava `[hidden]` (o CSS dos sites até tem a regra, mas com
  `:where(:not(...))`, que o motor não lê). Elementos `hidden` apareciam na tela: é a explicação mais provável para o aviso do
  claude.ai estar visível mesmo com o perfil mandando escondê-lo, e vale também para o `#static-composer` e outros. Agora
  `hidden` esconde o elemento (menos `hidden="until-found"`), **antes** das regras da página, então um `display` próprio da
  página ainda o desfaz, como no navegador. Mudou `css.rs` (`estilo_completo_ultimo`), `layout.rs` e `diagnostico.rs` (o
  `hidden` agora entra sempre nos atributos do elemento) e há 3 testes novos em `css::testes`. **Rust não foi compilado aqui:
  o CI confirma.**
- **`indexedDB.open()` devolvia um objeto simples**, sem `addEventListener`. Bibliotecas como a `idb` (e as que ela alimenta)
  chamam `request.addEventListener('success'|'error')`: dava TypeError dentro de uma promessa e o app ficava esperando o banco
  sem nenhum erro visível. Agora a requisição é um `EventTarget` que dispara `error` (como um navegador sem banco). *Testado.*
- **`navigator.locks` (Web Locks) não existia.** Código que o usa sem checar quebrava. Agora há `request` (fila por nome,
  `ifAvailable`) e `query`. *Testado.*
- **Mais pistas no Diagnóstico**, porque o motivo de a tela não montar continua sem prova:
  - pedidos de rede que falharam ou voltaram com status 400 ou mais (até 25) aparecem em "Erros", com método e endereço;
  - `console.warn` (os 20 primeiros) e `console.error` aparecem em "Erros", com `Error` e objetos legíveis;
  - `reportError` ganhou prefixo e formato legível;
  - a espera no modo vivo passou de "2,5 s" para no mínimo 8 s e até 20 s (antes o relatório fechava antes de o app terminar).

### Rodada 8: o que os relatórios do claude.ai e do arena.ai mostraram

Os relatórios novos ainda eram do build da rodada 6 (sem as seções da rodada 7), mas já dizem bastante:

- **arena.ai:** o tema escuro agora chega (`<html class="dark" style="color-scheme: dark">`) e as cores do texto saem
  certas (claro sobre escuro). Com isso o diagnóstico das cores do arena.ai está limpo; o que sobra nele é layout
  (botões que quebram linha, campo de texto desalinhado), não cor.
- **claude.ai: o app demora para iniciar, e o aviso é só a tela de espera.** O JavaScript roda sem erros, mas o `#root`
  ainda está vazio quando a primeira exibição termina. O app monta a tela depois, no modo vivo, e é isso que aparece
  "do nada". O aviso "navegador desatualizado" é o `#js-cannot-start`, que a página mostra enquanto o app não iniciou.
  Agora o perfil do claude.ai o esconde (`css` no perfil), então a primeira pintura fica em branco em vez de mostrar um
  aviso errado.
- **Diagnóstico espera o modo vivo.** Antes, o relatório fechava a sessão logo na primeira exibição e mostrava o
  `#root` vazio. Agora espera até 10 s (ou 2 s sem mudança) e usa o último HTML que o app montou, que é a página que você vê,
  e usa o `tempoJS` do perfil do site. O relatório ganhou a linha "Espera no modo vivo".
- **Diagnóstico:** a contagem de elementos não conta mais `<length>`, `<color>` etc. de dentro de `<style>`.

### Rodada 7: claude.ai abre; faltam cores e tema escuro

Com a rodada 6, o claude.ai passou a abrir no Nusky (era a correção do `await`/regex), mas sem estilo: todo o texto sai
azul, como o texto de link. O arena.ai tem o mesmo sintoma em menor grau. Sem ver o CSS do site, a causa mais provável é um
valor de cor que o motor não lê. Em vez de apostar de novo:

- **Diagnóstico: "CORES QUE O MOTOR NÃO ENTENDEU".** O motor agora anota cada função de cor (`rgb`, `hsl`, `oklch`,
  `color-mix`, `light-dark`...) que não conseguiu ler e lista as 15 mais frequentes, com a contagem. Isso mostra, site a
  site, exatamente qual sintaxe de cor falta (`cor_alfa` em `css.rs`; teste em `css::testes`).
- **Diagnóstico: tema.** O relatório traz "Tema dos sites: automático ligado/desligado, noturno manual..." e "Tema entregue
  aos sites: claro/escuro". Os sites aparecem claros no Nusky e escuros no Safari porque o Nusky só entrega
  `prefers-color-scheme: dark` com "Automático" ligado em Ajustes e o iPhone no escuro, ou com "Forçar modo noturno".
  O relatório do arena.ai mostrou `color-scheme: light`, então o site recebeu tema claro. Nada foi mudado no
  comportamento; falta saber o valor dos ajustes.

### Rodada 6: relatórios do Diagnóstico (ChatGPT, claude.ai, GitHub, YouTube)

Os relatórios mostraram o que estava acontecendo de verdade. O CSS do GitHub agora carrega (20 folhas, 2,5 MB) e a
Wikipédia, o arena.ai e o GitHub renderizam estilo. O que faltava:

- **ChatGPT em branco: causa achada.** O módulo `538990.f894669a06.js` termina com `A=(z=await z).a`: um `await` no
  nível do arquivo, mas dentro de parênteses. A detecção de "módulo assíncrono" só reconhecia `await` com profundidade
  zero (contando parênteses), então o módulo ficava síncrono e o `await` virava nome de variável: `Unexpected
  identifier 'z'. Expected ')' to end a compound expression`. Agora a detecção conta só a profundidade de *corpos de
  função*: `await` dentro de parênteses, listas, `try`, `if` e `for await` conta como topo; `await` dentro de funções,
  não. Testado contra o ESM nativo do Node com o mesmo padrão do chunk (auto-importação incluída).
- **GitHub: `Can't find variable: HTMLMetaElement` / `HTMLLIElement`.** O ambiente só tinha 18 interfaces `HTML*Element`,
  todas apelidos de `HTMLElement` (então `div instanceof HTMLLIElement` dava `true`). Agora há todas as ~70, cada uma
  conferindo a tag no `instanceof`. A mensagem "Error / Looks like something went wrong!" do GitHub é o erro de React #185
  (laço de atualização), que **não** está resolvido; o relatório agora mostra mais para investigar.
- **claude.ai: o modo honesto piorou e foi desligado.** O relatório mostra que o `index-*.js` falha com `Invalid regular
  expression: invalid group specifier name` (regex com lookbehind), e o modo honesto tirava o motor de reserva de regex.
  O perfil do claude.ai ficou só com o tempo de espera maior, e o modo honesto não mexe mais no `RegExp`. Também
  endureci a reescrita de regex com lookbehind: agora ela acha o regex logo depois de `)` ou `}` e dentro de `${ }` de
  templates (antes só achava depois de operadores). Se o erro do claude.ai continuar, o novo relatório diz qual é.
- **YouTube: causa ainda desconhecida.** O JavaScript roda sem erros (21 scripts, `body.loading` vira `body`) mas só 3
  pedidos de rede acontecem, e nada é desenhado. O Diagnóstico agora lista os elementos que o app deixou na página
  (total, tags mais comuns e os personalizados, como `ytm-app`) e corta imagens embutidas do trecho do corpo, que
  ocupavam o espaço todo.

### Rodada 5: comparação com o Safari do mesmo iPhone 6s (claude.ai, arena.ai, GitHub, YouTube, ChatGPT)

Os prints do Safari mostram os cinco sites funcionando no mesmo aparelho, inclusive o claude.ai. Isso corrige a rodada
anterior, que dava o claude.ai como impossível: se o Safari abre, o bloqueio não é só "iOS 15 é velho demais", e sim algo
que o Nusky diz ter (ou deixa de ter) e o Safari não.

**Nada desta rodada foi compilado nem rodou no aparelho** (o ambiente de trabalho não tem Rust nem Swift). O que está
marcado *Testado* rodou no Node, contra o mesmo JavaScript que o app carrega. O resto depende do CI e do iPhone.

- **GitHub sem estilo (a causa mais provável).** O carregador de CSS aceitava no máximo 8 folhas, 400 KB cada e 1 MB no
  total. O GitHub manda mais de 10 folhas e a principal passa de 400 KB, então a página chegava ao motor quase sem CSS:
  "Skip to content" e "Navigation Menu" visíveis, menu aberto, caixas cinzas de carregamento. Os limites agora são 40
  folhas, 3 MB cada e 6 MB no total (`FolhasExternas.swift`). Também passam a valer: `<link>` sem aspas
  (`href=/a.css`), `rel="preload" as="style"`, folhas com `media` que não combina com a tela (impressão, tema escuro
  quando o site está claro, `min-width` maior que a tela) são puladas, `<noscript>` e comentários são ignorados, folha
  com byte fora do UTF-8 não é mais descartada, e há uma segunda tentativa quando a rede falha.
- **`PodaCSS`.** Antes de entregar o CSS ao motor, tira comentários, `@font-face`, `@keyframes`, `@media print` e
  espaços repetidos (o motor já ignorava essas regras). Na amostra sintética de 2,3 MB, 24% a menos em ~100 ms no Node.
  A lógica foi testada em JavaScript (`testes/js/poda_css.js`, 16 casos) e transcrita para Swift. Números reais de
  sites ainda não foram medidos.
- **Cores modernas (arena.ai).** O leitor de cores só entendia `#hex`, `rgb()`, `hsl()` e 17 nomes. O Tailwind 4, que o
  arena.ai usa, escreve cores em `oklch()` e `color-mix()`: elas eram descartadas e o texto caía na cor padrão do link
  (o "Sign up for free" azul do print). Novo módulo `engine/src/cores.rs`: os 148 nomes do CSS, `hwb()`, `lab()`, `lch()`,
  `oklab()`, `oklch()`, `color()`, `color-mix()` e `light-dark()`. Cor fora da gama perde saturação até caber, como no
  Safari. As contas foram conferidas em JavaScript contra valores conhecidos (red-500 do Tailwind = 251, 44, 54);
  os testes em Rust (`cargo test`) usam esses valores. **Ainda não compilado.**
- **Elementos personalizados de verdade (YouTube).** `customElements.define` só guardava o nome e nenhum componente era
  criado: é a explicação mais provável para o `m.youtube.com` mostrar só um quadrado preto, e também afeta Polymer, Lit e
  os componentes do GitHub. Agora há construtor, `attributeChangedCallback`, `connectedCallback`, `disconnectedCallback`,
  upgrade de elementos que já estavam na página, `whenDefined`, `upgrade` e `attachInternals`. Os ganchos só são
  instalados no primeiro `define`. *Testado* (`teste_componentes.js`). **Não garante** que o YouTube abra: pode haver
  outras causas.
- **Sombra (Shadow DOM) e `<slot>`.** `attachShadow` devolvia um fragmento solto que nunca aparecia na página. Agora a
  sombra é "achatada" na hora de montar o HTML (a sombra, com os filhos do hospedeiro nos `<slot>`), o clique sobe da
  sombra para o hospedeiro e `shadowRoot.innerHTML` funciona. *Testado.*
- **Folhas de estilo.** `insertRule`, `deleteRule`, `replaceSync`, `new CSSStyleSheet()`, `<style>.sheet.cssRules`,
  `document.styleSheets` e `adoptedStyleSheets` (na página e na sombra) agora chegam à página. Antes o `insertRule`
  não fazia nada, e bibliotecas de CSS-em-JS (que deixam o `<style>` vazio) perdiam todo o estilo. *Testado.*
- **JavaScript novo que o iOS 15 não tem.** `Promise.withResolvers`, `Array.fromAsync`, `Object.groupBy`,
  `Map.groupBy`, `toSorted`/`toReversed`/`toSpliced`/`with`, métodos de `Set` (`union`...), `isWellFormed`,
  `URL.canParse`, `AbortSignal.any`, `Symbol.dispose`, `ArrayBuffer.transfer` e helpers de `Iterator`. Cada um só
  entra se o motor não tiver. A flag `v` de regex tenta a `u` quando a expressão serve para as duas. *Testado.*
- **Perfis por site (`PerfisDeSite.swift`).** Até agora **não existia** um lugar para ajuste de um site só (a lista de
  sites serve para a busca, não guarda correções). Criei um: cada perfil vale só para o domínio dele e seus subdomínios.
  Campos: `agente` (mobile / ios17 / desktop / texto), `css`, `js`, `honesto`, `semJS`, `tempoJS`, `maxFolhas`,
  `ignorarScripts`. A tabela de fábrica está no arquivo; um campo `"perfis"` na lista de sites baixada vale por cima, então
  um conserto novo pode chegar pelo botão "Atualizar só a lista de sites".
- **Modo honesto (experimento para o claude.ai).** O Nusky empresta ao site recursos que o iOS 15 não tem
  (`TextDecoderStream`, `AbortSignal.timeout`, regex com lookbehind...). Se o claude.ai escolhe a versão do código pelo
  que existe, ele manda ao Nusky o código novo demais, e o Safari, sem esses recursos, recebe o código antigo que
  funciona. No perfil `claude.ai` o modo honesto esconde esses recursos. É uma hipótese que bate com o print do
  Safari, **não uma certeza**. Se não resolver, o próximo diagnóstico do claude.ai diz o que ele consulta.
- **Primeira pintura protegida.** Se a versão que o JavaScript monta fica sem texto e a do servidor tinha conteúdo, o
  app mantém a do servidor e anota "2ª pintura descartada" no diagnóstico, em vez de trocar por uma tela em branco.
- **Tempo de espera por site.** YouTube, ChatGPT e arena.ai esperam mais pela primeira exibição (8 a 10 s, em vez de 6).
- **Diagnóstico.** A linha de cada página no relatório agora traz o resumo do CSS (folhas pedidas e recebidas, KB) e o
  perfil usado.

**ChatGPT em branco:** não achei causa com certeza. As mudanças acima (componentes, folhas, JavaScript novo, tempo)
podem resolver, mas se continuar em branco, mande o relatório do Diagnóstico desse site: a lista de erros diz o que
falta.

### Rodada 4: o que os diagnósticos de claude.ai, arena.ai, chatgpt.com, github.com e youtube mostraram

**Correção de uma hipótese minha.** Eu tinha dito que o claude.ai falhava por causa do `CSS.supports`. Os diagnósticos
mostraram outra coisa: o `<html>` do site declara `data-browser-floor="…safari:17,ios:17"` (iOS 17 como mínimo) e 20 dos
pacotes dele usam regex com *lookbehind*, que o JavaScriptCore só entende a partir do Safari 16.4. Isso não tem conserto
dentro do app. O mesmo vale para o Safari do iPhone 6s. Os ajustes de `CSS.supports` e `matchMedia` continuam valendo
para outros sites, mas não eram a causa.

- **Observadores de verdade.** `ResizeObserver`, `IntersectionObserver` e `PerformanceObserver` eram apelidos do
  `MutationObserver`, e ele era um objeto vazio que nunca avisava ninguém. Agora o `MutationObserver` registra
  `childList`, `attributes` (com `attributeFilter` e `oldValue`), `characterData` e `subtree`. O `IntersectionObserver`
  e o `ResizeObserver` avisam uma vez que o elemento está visível e com a largura da tela, com trava contra
  "carregar mais" em laço. Era a causa mais provável do YouTube abrir vazio sem nenhum erro. *Testado.*
- **`<template>.content`.** O GitHub falhava com `undefined is not an object (evaluating 'f.content.appendChild')` nos
  três pacotes principais. *Testado.*
- **`await` no nível do arquivo nos módulos.** O ChatGPT usa; o motor não aceitava (`Unexpected identifier`). O módulo
  passa a rodar como função assíncrona, quem depende dele espera, e a ordem entre módulos e scripts se mantém.
  Comparado com o ESM do Node em 5 casos, mais o caso de erro e o de ordem. *Testado.*
- **`static { }` de classe** (arena.ai e o `vendor-intl` do claude.ai). O iOS 15 não lê esse bloco. Quando um script falha
  ao ler, o app o reescreve (cada bloco vira um campo estático com os mesmos comandos) e tenta de novo. Só roda
  nos scripts que falharam, então os outros não pagam nada. Cobre script inline, externo e módulo. *Testado com um iOS 15
  simulado; confirmação no aparelho pendente.*
- **Regex com lookbehind** (`(?<=…)`, `(?<!…)`), que o iOS 15 não lê e que derrubava 20 pacotes do claude.ai. Há um motor de
  regex próprio em JavaScript (`AmbienteJSModerno.swift`). O `RegExp` global recorre a ele quando o nativo recusa uma expressão
  com lookbehind, e as regex literais dos scripts que falham ao ler são reescritas para usá-lo. As demais continuam nativas.
  Comparado com o regex do Node em ~1.900 padrões escritos à mão (0 diferenças) e 40.000 aleatórios (7 diferenças, todas em
  regex com um grupo de captura *dentro* do lookbehind: o trecho capturado ali pode diferir). *Testado.*
  Isso remove um bloqueio do claude.ai, mas **não garante** que ele abra: o site também declara iOS 17 como mínimo e pode usar
  outros recursos que ainda faltam.
- **Mensagem de erro com o trecho.** Quando um script não chega a rodar, o erro agora mostra o código perto do ponto
  da falha. Assim o próximo diagnóstico aponta a causa em vez de uma coluna.
- **`CryptoKey`, `SubtleCrypto` e `Crypto`** (o ChatGPT falhava com `Can't find variable: CryptoKey`).

### Páginas que abriam erradas, continuação

- Sublinhado dos links: o motor não lê `text-decoration`, então só páginas **sem CSS** sublinham links. Nova função
  `Apresentacao.paginaTemCSS`.
- `position: fixed` passa a ocupar o lugar dele no fluxo da página (antes ficava solto, sem espaço, e o menu do globo
  se empilhava na lateral por cima do texto). Ele ainda não vai para o fim da página.


Esta entrega junta tudo que foi feito em três rodadas de trabalho. Cada item diz se foi **medido**, **testado**
(teste automático que roda no CI) ou **só revisado** (escrito e lido com cuidado, mas ainda não compilado nem
rodado no iPhone: o CI do GitHub é quem confirma).

### Carregamento de páginas

- **Pintura em duas fases.** O app deixou de esperar o JavaScript para mostrar a página. Assim que o HTML e o CSS
  chegam, ele desenha o HTML que o servidor mandou (1ª pintura). O JavaScript termina depois e o app troca pela
  versão dele (2ª pintura), mantendo a posição da rolagem. Sites que já vêm prontos (notícias) aparecem logo;
  os que dependem de JavaScript ganham o conteúdo na troca. *Só revisado.*
- **CSS e JavaScript ao mesmo tempo.** Antes: baixava o HTML, depois todo o CSS, e só então rodava o JavaScript.
  Agora o CSS e o JavaScript começam juntos. *Só revisado.*
- **Uma sessão de rede para HTML, CSS e scripts.** Antes cada página criava uma sessão nova (refazendo DNS, TCP e
  TLS) e o CSS usava outra. Agora é uma só, com conexão HTTP/2 reaproveitada, cache em disco de 96 MB e prioridade
  alta para a página que você pediu. Sair da página antes de terminar cancela o download. *Só revisado.*
- **Scripts em paralelo.** Antes um script só começava a baixar quando o anterior terminava. Agora todos (até 64)
  são pedidos de uma vez, e a execução continua na ordem da página. *Testado.*
- **Tempos por etapa no Diagnóstico.** O relatório de desempenho mostra, por página, quanto levou o HTML, o CSS,
  a 1ª pintura, o JavaScript e a 2ª pintura. Serve para ver onde o tempo vai de verdade. *Só revisado.*

### Páginas que abriam erradas (globo.com, arena.ai)

- **Fundo e texto ilegíveis no modo escuro.** Com o iPhone no escuro, páginas sem fundo próprio ficavam com fundo
  preto mas o texto que o site colorira (cinza escuro) continuava escuro. Agora a página sem fundo próprio é
  branca, como no Safari. O conteúdo só escurece com "forçar modo noturno" ou quando o próprio site tem tema
  escuro. *Só revisado.*
- **`@layer` e `@supports`.** O motor jogava fora o bloco inteiro de qualquer regra que não fosse `@media`. Sites
  modernos (Tailwind 4, entre outros) colocam quase todo o CSS dentro de `@layer`. Agora o conteúdo vale.
  `@supports not (...)` continua de fora. *Teste unitário escrito; roda no CI.*
- **`@media` além da largura.** Antes qualquer outra condição fazia o bloco inteiro ser ignorado. Agora o motor
  entende orientação (em pé), toque (sem hover, ponteiro grosso), resolução 2x, sem redução de movimento,
  altura da tela, a sintaxe de faixa `(width >= 40rem)` e `(400px <= width <= 700px)` do Tailwind 4, e
  `prefers-color-scheme`, que segue o tema real do aparelho (o mesmo valor que o JavaScript recebe).
  *Testes unitários escritos; rodam no CI.*
- **Tema do aparelho chega ao motor.** Nova função `nusky_definir_escuro` na ponte entre Swift e Rust.

### JavaScript

- **JavaScript vivo.** O contexto não é mais destruído depois dos 6 segundos. Os 6 s viram só o orçamento da
  primeira exibição. Depois, temporizadores seguem em tempo real, fetch/XHR continuam e o toque vira clique de
  verdade (pointer, touch, mouse, click, com as ações padrão de link, label, checkbox e details). O DOM conta as
  próprias mudanças e a tela só é redesenhada quando algo mudou. *JavaScript testado; Swift só revisado.*
- **Cadência adaptativa.** Os temporizadores não têm piso artificial (mínimo de 4 ms, como num navegador). Só os
  quadros de animação que a tela não conseguiria mostrar deixam de ser calculados, de acordo com o custo medido
  de desenhar a página. *Só revisado.*
- **Módulos ES.** `<script type="module">`, `import()` dinâmico, mapas de importação e `modulepreload`. Antes eram
  ignorados, então sites feitos com Vite, Svelte e Astro abriam sem JavaScript. O módulo é reescrito por tokens
  (strings, templates, regex e comentários não confundem a leitura). Dez casos conferem com o ESM nativo do Node;
  o transformador passou por 961 arquivos CommonJS reais (nenhum alterado) e 100 módulos ESM reais (98 válidos,
  2 fora do escopo: um `#!` e um `await` no nível do arquivo). *Testado.*
- **Scripts como Script, não como `eval`.** Corrige um bug do motor original: `const`, `let` e `class` do topo
  de um script ficavam invisíveis para o seguinte. Agora são compartilhados, como num navegador. O texto dos
  scripts externos fica no lado nativo e nunca vira string do JavaScript (antes eram várias cópias de pacotes de
  megabytes). Aceita pacotes de até 8 MB (antes 3 MB). *JavaScript testado; Swift só revisado.*
- **Uma máquina virtual de JavaScript para todas as páginas.** O JavaScriptCore guarda o código já compilado
  dentro dela, então o mesmo script em outra página pode não precisar ser compilado de novo. *É uma aposta: não
  confirmei que o cache de código funciona nesse caminho.*
- **DOM mais rápido** (medido no Node, tempo relativo, mesma máquina):
  - `getElementById` com ids diferentes (5000 chamadas): de 1946 ms para 17 ms.
  - `getElementById` repetido: de 3123 ms para 3,7 ms.
  - `querySelectorAll('.x')`: 12 vezes mais rápido.
  - `firstElementChild` e `childElementCount`: 9 vezes mais rápido.
  - Montar 5000 elementos: sem diferença (mediana 48 ms antes, 44 ms depois).
  O índice de ids é conferido a cada acerto e foi testado com ~8000 consultas e mutações aleatórias sem nenhuma
  divergência. *Testado.*
- **Menos redesenho à toa.** Escrever o mesmo valor num atributo, numa classe ou num texto não conta mais como
  mudança. *Testado.*
- **Handlers `onclick="..."` em atributo** passam a executar. *Testado.*
- **Memória.** Menos de 90 MB livres ou alerta do sistema: coleta de lixo, descarte da máquina virtual e, se
  continuar apertado, fecha o JavaScript vivo. Segundo plano pausa os temporizadores. *Só revisado.*

### Ajustes

- Novo: **JavaScript interativo** (liga/desliga o modo vivo).
- Novo: **Bloquear rastreadores** (Google Analytics, Meta Pixel, Hotjar e outros). **Desligado por padrão**, porque
  bloquear é cortar, não otimizar, e alguns sites dependem desses scripts.

### Testes e CI

- Os testes de JavaScript agora rodam sobre o código que o app realmente usa (`testes/js/extrair.js` gera o
  `ambiente.js` a partir do `AmbienteJS.swift`). O arquivo `testes/js/ambiente.js` do repositório era um trecho
  de Swift com extensão errada, então o teste nunca rodou nele.
- Novo job `test-js` no CI. Suíte com 5 arquivos: motor do DOM, modo vivo, avaliação nativa, módulos ES (com
  comparação contra o ESM do Node) e índice de ids com mutações aleatórias.
- Testes unitários novos no motor Rust para o toque do JavaScript, `@layer`, `@supports` e `@media`.

### Bugs meus encontrados e corrigidos durante o trabalho

- Contagem dupla de scripts bloqueados (a pré-carga e a execução contavam o mesmo script).
- Toque em lista com clique delegado chegava com o alvo errado (o `ul`, não o `li`).
- Listener de clique adicionado depois do primeiro desenho não avisava que a página mudou, então o elemento nunca
  era marcado como clicável.
- O limite de tempo virtual deixava timers órfãos em vez de entregá-los ao modo vivo.

### Limitações conhecidas

- **Barra fixa embaixo** (como a Destaques/Vídeos/Jogos do globo) aparece no topo: o motor ignora `bottom` em
  `position: fixed` e desenha o elemento onde ele está no HTML. Corrigir exige mexer no layout do Rust e não
  quis arriscar o seu build sem poder compilar.
- Ícones e logos em SVG complexos, fontes próprias do site, bordas arredondadas em imagens e selos sobrepostos
  seguem diferentes do Safari.
- Só dá para tocar onde há texto ou imagem; botão só de ícone SVG ou de fundo CSS não recebe o toque.
- Dependências circulares de módulos podem ler valores ainda vazios.
- Regex com *lookbehind* e outras sintaxes do Safari 16.4 em diante não têm como rodar no iOS 15.
- Sites que têm tema escuro só por JavaScript e não por CSS podem ficar com tema misturado.
