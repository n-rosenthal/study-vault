(function () {
  var ROTULOS = {
    definicao: 'Definição', formalizacao: 'Formalização', realizacao: 'Realização',
    conceito: 'Conceito', estudo: 'Estudo', sintese: 'Síntese',
    referencia: 'Referência', autor: 'Autor'
  };

  function normalizar(caminho) {
    try { caminho = decodeURI(caminho); } catch (e) { /* mantém */ }
    return caminho.replace(/\.html$/, '').replace(/\/$/, '');
  }

  /* MathJax sob demanda --------------------------------------------- */
  var espera = null;
  function garantirMathJax(cb) {
    if (window.MathJax && window.MathJax.typesetPromise) { cb(); return; }
    var jaTem = document.querySelector('script[src*="mathjax"]');
    if (!jaTem && !espera) {
      window.MathJax = window.MathJax || {
        tex: { inlineMath: [['\\(', '\\)']], displayMath: [['\\[', '\\]']] },
        startup: { typeset: false }
      };
      var s = document.createElement('script');
      s.src = 'https://cdn.jsdelivr.net/npm/mathjax@3/es5/tex-mml-chtml.js';
      s.async = true;
      document.head.appendChild(s);
    }
    if (!espera) {
      var tentativas = 0;
      espera = setInterval(function () {
        tentativas++;
        if (window.MathJax && window.MathJax.typesetPromise) {
          clearInterval(espera); espera = null; cb();
        } else if (tentativas > 100) { clearInterval(espera); espera = null; }
      }, 100);
    }
  }

  window.nrTypeset = function (el) {
    if (!el || !/\\\(|\\\[/.test(el.textContent)) return Promise.resolve();
    return new Promise(function (ok) {
      garantirMathJax(function () {
        window.MathJax.typesetPromise([el]).then(ok, ok);
      });
    });
  };

  if (!window.matchMedia || !window.matchMedia('(hover: hover)').matches) return;

  /* Cartão ----------------------------------------------------------- */
  var mapa = null, promessa = null, painel = null;
  var tAbrir = null, tFechar = null, linkAtual = null;

  function carregar() {
    if (!promessa) {
      promessa = fetch('/previas.json')
        .then(function (r) { return r.json(); })
        .then(function (d) {
          mapa = {};
          Object.keys(d).forEach(function (k) { mapa[normalizar(k)] = d[k]; });
        })
        .catch(function () { mapa = {}; });
    }
    return promessa;
  }

  function el(tag, classe, texto) {
    var e = document.createElement(tag);
    if (classe) e.className = classe;
    if (texto) e.textContent = texto;
    return e;
  }

  function cancelarFechar() { clearTimeout(tFechar); }
  function agendarFechar() {
    clearTimeout(tFechar);
    tFechar = setTimeout(function () {
      if (painel) painel.hidden = true;
      linkAtual = null;
    }, 200);
  }

  function criarPainel() {
    painel = el('div', 'previa');
    painel.setAttribute('role', 'tooltip');
    painel.hidden = true;
    painel.addEventListener('mouseenter', cancelarFechar);
    painel.addEventListener('mouseleave', agendarFechar);
    document.body.appendChild(painel);
  }

  function alvo(no) {
    var a = no && no.closest ? no.closest('#content a[href]') : null;
    if (!a || a.closest('.card, .nav, #table-of-contents, .previa')) return null;
    return a;
  }

  function dadosDe(a) {
    var u;
    try { u = new URL(a.href, location.href); } catch (e) { return null; }
    if (u.origin !== location.origin) return null;
    var chave = normalizar(u.pathname);
    if (chave === normalizar(location.pathname) || !mapa[chave]) return null;
    return { dados: mapa[chave], caminho: u.pathname };
  }

  function posicionar(a) {
    var rs = a.getClientRects();
    var r = rs.length ? rs[0] : a.getBoundingClientRect();
    var w = painel.offsetWidth, h = painel.offsetHeight;
    var x = Math.min(Math.max(8, r.left), window.innerWidth - w - 8);
    var y = r.bottom + 8;
    if (y + h > window.innerHeight - 8) y = Math.max(8, r.top - h - 8);
    painel.style.left = x + 'px';
    painel.style.top = y + 'px';
  }

  function mostrar(a) {
    carregar().then(function () {
      if (linkAtual !== a) return;
      var r = dadosDe(a);
      if (!r) return;
      if (!painel) criarPainel();
      var d = r.dados;
      var tipo = /^[a-z-]+$/.test(d.tipo) ? d.tipo : 'estudo';
      painel.style.setProperty('--tipo-cor', 'var(--c-' + tipo + ', var(--destaque))');
      painel.textContent = '';
      var cab = el('div', 'previa-cab');
      cab.appendChild(el('span', 'previa-tipo', ROTULOS[tipo] || tipo));
      if (d.status) cab.appendChild(el('span', 'previa-status', d.status));
      painel.appendChild(cab);
      painel.appendChild(el('div', 'previa-titulo', d.titulo));
      var corpo = el('div', 'previa-corpo');
      corpo.innerHTML = d.html;           /* HTML gerado pelo build a partir das suas notas */
      painel.appendChild(corpo);
      var abrir = el('a', 'previa-abrir', 'Abrir nota →');
      abrir.href = r.caminho;
      painel.appendChild(abrir);
      painel.hidden = false;
      posicionar(a);
      window.nrTypeset(painel).then(function () {
        if (!painel.hidden && linkAtual === a) posicionar(a);
      });
    });
  }

  function abrirComAtraso(a) {
    cancelarFechar();
    if (a === linkAtual && painel && !painel.hidden) return;
    linkAtual = a;
    clearTimeout(tAbrir);
    tAbrir = setTimeout(function () { mostrar(a); }, 250);
  }

  document.addEventListener('mouseover', function (e) {
    var a = alvo(e.target);
    if (a) abrirComAtraso(a);
  });
  document.addEventListener('mouseout', function (e) {
    var a = alvo(e.target);
    if (!a || (e.relatedTarget && a.contains(e.relatedTarget))) return;
    clearTimeout(tAbrir);
    agendarFechar();
  });
  document.addEventListener('focusin', function (e) {
    var a = alvo(e.target);
    if (a) abrirComAtraso(a);
  });
  document.addEventListener('focusout', function (e) {
    if (alvo(e.target)) { clearTimeout(tAbrir); agendarFechar(); }
  });
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && painel) { painel.hidden = true; linkAtual = null; }
  });
})();
