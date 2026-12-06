(function () {
  function iniciar() {
    var barra = document.querySelector('.galeria-barra');
    if (!barra) return;
    var cards = [].slice.call(document.querySelectorAll('.card'));
    var grupos = [].slice.call(document.querySelectorAll('.cards'));
    var chips = [].slice.call(barra.querySelectorAll('.chip'));
    var campo = barra.querySelector('#filtro-notas');
    var contagem = barra.querySelector('.galeria-contagem');
    var estado = { tipo: '', tag: '', q: '' };

    function lerHash() {
      var p = new URLSearchParams(location.hash.slice(1));
      estado.tipo = p.get('tipo') || '';
      estado.tag = p.get('tag') || '';
      estado.q = p.get('q') || '';
      campo.value = estado.q;
    }

    function gravarHash() {
      var p = new URLSearchParams();
      if (estado.tipo) p.set('tipo', estado.tipo);
      if (estado.tag) p.set('tag', estado.tag);
      if (estado.q) p.set('q', estado.q);
      var h = p.toString();
      history.replaceState(null, '', location.pathname + location.search + (h ? '#' + h : ''));
    }

    function aplicar() {
      var q = estado.q.trim().toLowerCase();
      var visiveis = 0;
      cards.forEach(function (c) {
        var ok = (!estado.tipo || c.dataset.tipo === estado.tipo) &&
                 (!estado.tag || (' ' + c.dataset.tags + ' ').indexOf(' ' + estado.tag + ' ') >= 0) &&
                 (!q || c.dataset.busca.indexOf(q) >= 0);
        c.hidden = !ok;
        if (ok) visiveis++;
      });
      grupos.forEach(function (g) {
        var alvo = g.closest('.outline-2') || g;
        alvo.hidden = !g.querySelector('.card:not([hidden])');
      });
      chips.forEach(function (b) {
        b.setAttribute('aria-pressed', estado[b.dataset.grupo] === b.dataset.valor ? 'true' : 'false');
      });
      contagem.textContent = visiveis + (visiveis === 1 ? ' nota' : ' notas');
      gravarHash();
    }

    chips.forEach(function (b) {
      b.addEventListener('click', function () {
        var g = b.dataset.grupo;
        estado[g] = estado[g] === b.dataset.valor ? '' : b.dataset.valor;
        aplicar();
      });
    });
    campo.addEventListener('input', function () { estado.q = campo.value; aplicar(); });

    lerHash();
    aplicar();
    if (window.nrTypeset) window.nrTypeset(document.getElementById('content'));
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', iniciar);
  } else {
    iniciar();
  }
})();
