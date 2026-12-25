// Heisuca TV: serviço do Smart Hub (id HeisucaTV1.preview, declarado no config.xml pelo scripts/pacote-tv).
// O app manda os cartões num app-control (chave "preview" = JSON sections/tiles); aqui eles vão para
// webapis.preview.setPreviewData, ficam guardados e o app recebe o estado ("ok" ou o erro).
// A TV também liga este serviço sozinha (app em foco na barra de apps): sem cartões novos, reenvia os guardados.
// Roda no runtime de serviço do Tizen (ES5, CommonJS), fora do Vite. Nunca guarda token: só o que o cartão mostra.
var webapis = (typeof global !== 'undefined' && global.webapis) || null;
var erroWebapis = '';
if (!webapis) {
  try { webapis = require('$WEBAPIS/webapis/webapis.js'); } catch (e) { erroWebapis = String(e && e.message || e); }
}

var fs = null;
try { fs = require('fs'); } catch (e) { fs = null; }
var PASTAS = ['/opt/usr/home/owner/apps_rw/HeisucaTV1/data', '/opt/usr/home/owner/apps_rw/HeisucaTV1/shared/data'];
var ARQUIVO = 'smarthub.json';

function guardar(texto) {
  if (!fs) return;
  for (var i = 0; i < PASTAS.length; i++) {
    try { fs.writeFileSync(PASTAS[i] + '/' + ARQUIVO, texto); return; } catch (e) { /* tenta a próxima */ }
  }
}

function ler() {
  if (!fs) return null;
  for (var i = 0; i < PASTAS.length; i++) {
    try { return fs.readFileSync(PASTAS[i] + '/' + ARQUIVO, 'utf8'); } catch (e) { /* tenta a próxima */ }
  }
  return null;
}

// pedidos em andamento: o serviço só sai quando não sobra nenhum (um pedido novo cancela a saída marcada)
var abertos = 0;
var saida = null;

function responder(pedido, estado) {
  try {
    if (pedido) pedido.replyResult([new tizen.ApplicationControlData('estado', [estado])]);
  } catch (e) { /* o app desiste sozinho em 20 s */ }
  abertos = Math.max(0, abertos - 1);
  if (abertos > 0) return;
  if (saida) clearTimeout(saida);
  saida = setTimeout(function () {
    saida = null;
    if (abertos > 0) return;
    try { tizen.application.getCurrentApplication().exit(); } catch (e) { /* já saiu */ }
  }, 500);
}

function publicar(pedido, json, depois) {
  if (!webapis || !webapis.preview) { responder(pedido, 'sem webapis.preview ' + erroWebapis); return; }
  try {
    webapis.preview.setPreviewData(json,
      function () { if (depois) depois(); responder(pedido, 'ok'); },
      function (e) { responder(pedido, 'falhou ' + (e && (e.name + ' ' + e.message))); });
  } catch (e) {
    responder(pedido, 'exceção ' + (e && e.message));
  }
}

module.exports.onStart = function () {};

module.exports.onRequest = function () {
  abertos++;
  if (saida) { clearTimeout(saida); saida = null; }
  var pedido = null;
  var json = null;
  try {
    pedido = tizen.application.getCurrentApplication().getRequestedAppControl();
    var dados = (pedido && pedido.appControl && pedido.appControl.data) || [];
    for (var i = 0; i < dados.length; i++) {
      if (dados[i].key === 'preview') json = dados[i].value[0];
    }
  } catch (e) { /* ligado pela TV, sem pedido do app */ }
  if (json) { publicar(pedido, json, function () { guardar(json); }); return; }
  var antes = ler();
  if (antes) publicar(pedido, antes, null);
  else responder(pedido, 'nada guardado');
};

module.exports.onExit = function () {};
