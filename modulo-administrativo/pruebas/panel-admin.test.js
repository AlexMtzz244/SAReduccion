/**
 * Pruebas del modulo administrativo (Equipos 1, 2, 4 y 6), sin BD ni navegador:
 * ejecutan panel-admin.html, convocatorias-admin.html,
 * convocatorias-crear-editar.html y historial-convocatorias.html en jsdom.
 * Uso: node panel-admin.test.js
 */
'use strict';

let JSDOM;
let VirtualConsole;
try {
  ({ JSDOM, VirtualConsole } = require('jsdom'));
} catch (e) {
  ({ JSDOM, VirtualConsole } = require(pathFallback()));
}
function pathFallback() {
  return require('path').resolve(__dirname, '..', '..', 'modulo-solicitante', 'pruebas', 'node_modules', 'jsdom');
}

const fs = require('fs');
const path = require('path');
const { pathToFileURL } = require('url');

const RAIZ = path.resolve(__dirname, '..') + path.sep;
const COMPARTIDO = path.resolve(RAIZ, '..', 'modulo-compartido') + path.sep;

function espera(cond, ms) {
  return new Promise((ok, mal) => {
    const t0 = Date.now();
    (function r() {
      let v;
      try { v = cond(); } catch (e) { v = false; }
      if (v) return ok(v);
      if (Date.now() - t0 > (ms || 3000)) return mal(new Error('timeout esperando condicion: ' + cond));
      setTimeout(r, 10);
    })();
  });
}

async function crear(archivoHtml, op) {
  op = op || {};
  const reqs = [];
  const sesion = op.sesion || { authenticated: true, role: 'ADMIN', identity: 'SA01', csrfToken: 'tok-adm-1' };
  const html = fs.readFileSync(path.join(RAIZ, archivoHtml), 'utf8')
    .replace(/<link[^>]+(googleapis|cdnjs|jsdelivr|itt-security\.css|itt-base\.css|administrativo\.css|convocatorias\.css|historial-convocatorias\.css)[^>]*>/g, '')
    .replace(/src="\/compartido\/([^"]+)"/g, (m, r) => 'src="' + pathToFileURL(COMPARTIDO + r.split('/').join(path.sep)).href + '"')
    .replace(/src="js\/([a-z0-9\-]+)\.js(\?[^"]*)?"/g, (m, n) => 'src="' + pathToFileURL(RAIZ + 'js' + path.sep + n + '.js').href + '"');

  const servidor = (metodo, url, headers, cuerpo) => {
    reqs.push({ metodo, url, headers, cuerpo });
    if (op.servidor) {
      const r = op.servidor(metodo, url, headers, cuerpo);
      if (r) return r;
    }
    if (url === '/api/auth/me') {
      return sesion.authenticated
        ? { status: 200, body: sesion }
        : { status: 401, body: Object.assign({ error: 'NOT_AUTHENTICATED', redirect: '/administrativo/login.html' }, sesion) };
    }
    return { status: 404, body: { error: 'No encontrado' } };
  };

  const consola = new VirtualConsole();
  const errores = [];
  consola.on('jsdomError', (e) => {
    const m = String(e.message || e);
    if (!/Could not load (link|img)/.test(m)) errores.push(m);
  });
  consola.on('error', (e) => errores.push(String(e)));

  const dom = new JSDOM(html, {
    url: 'http://localhost/administrativo/' + archivoHtml + (op.query || ''),
    runScripts: 'dangerously',
    resources: 'usable',
    pretendToBeVisual: true,
    virtualConsole: consola,
    beforeParse(w) {
      w.Element.prototype.scrollIntoView = () => {};
      if (w.HTMLDialogElement) {
        w.HTMLDialogElement.prototype.showModal = function () { this.open = true; };
        w.HTMLDialogElement.prototype.close = function () {
          this.open = false;
          this.dispatchEvent(new w.Event('close'));
        };
      }
      if (w.HTMLElement) {
        w.HTMLElement.prototype.reportValidity = function () { return true; };
      }
      w.fetch = async (url, o) => {
        o = o || {};
        const cuerpo = o.body ? JSON.parse(o.body) : null;
        const headers = {};
        if (o.headers && typeof o.headers.forEach === 'function') {
          o.headers.forEach((v, k) => {
            headers[k] = v;
            if (k.toLowerCase() === 'x-csrf-token') headers['X-CSRF-TOKEN'] = v;
          });
        } else {
          Object.assign(headers, o.headers || {});
        }
        const r = await servidor((o.method || 'GET').toUpperCase(), url, headers, cuerpo);
        const resp = {
          ok: r.status >= 200 && r.status < 300,
          status: r.status,
          statusText: '',
          json: async () => r.body,
        };
        resp.clone = () => resp;
        return resp;
      };
    },
  });

  const doc = dom.window.document;
  await espera(() => doc.readyState === 'complete');
  return { dom, w: dom.window, doc, reqs, errores };
}

let total = 0;
let fallos = 0;
function ok(cond, nombre) {
  total++;
  if (cond) console.log('  OK    ' + nombre);
  else { fallos++; console.log('  FALLA ' + nombre); }
}
const txt = (n) => (n ? n.textContent.replace(/\s+/g, ' ').trim() : null);

(async () => {
  console.log('\n[1] Panel administrativo: bandeja, filtros, orden, respuestas y decisiones');
  const convs = [
    {
      idConvocatoria: 900002, periodo: 2, anio: 2026, estado: 'ACTIVA', activa: true,
      fechaInicio: '2026-11-01', fechaFin: '2026-11-30',
      fechaLimiteAutorizacion: '2026-12-10', fechaLimiteAplicacion: '2026-12-20',
      tieneSolicitudes: true, tieneHistorial: false, puedeEliminar: false,
      puedeEditarFechas: true, puedeEditarMontos: true,
      montos: [{ idTipoSolicitud: 1, montoDeduccion: 500 }, { idTipoSolicitud: 2, montoDeduccion: 650 }],
    },
    {
      idConvocatoria: 900001, periodo: 1, anio: 2026, estado: 'CERRADA', activa: false,
      fechaInicio: '2026-07-01', fechaFin: '2026-07-15',
      fechaLimiteAutorizacion: '2026-07-30', fechaLimiteAplicacion: '2026-08-10',
      tieneSolicitudes: false, tieneHistorial: false, puedeEliminar: true,
      puedeEditarFechas: false, puedeEditarMontos: false,
      montos: [{ idTipoSolicitud: 1, montoDeduccion: 400 }, { idTipoSolicitud: 2, montoDeduccion: 550 }],
    },
    {
      idConvocatoria: 900003, periodo: 1, anio: 2025, estado: 'CERRADA', activa: false,
      fechaInicio: '2025-07-01', fechaFin: '2025-07-15',
      fechaLimiteAutorizacion: '2025-07-30', fechaLimiteAplicacion: '2025-08-10',
      tieneSolicitudes: false, tieneHistorial: true, puedeEliminar: true,
      puedeEditarFechas: false, puedeEditarMontos: false,
      montos: [{ idTipoSolicitud: 1, montoDeduccion: 400 }, { idTipoSolicitud: 2, montoDeduccion: 550 }],
    },
  ];
  const solicitudesBase = [
    {
      idSolicitud: 101, solicitante: '21281181', nombreSolicitante: '<img src=x onerror="window.xssTab=1">Sofia Lopez',
      tipoSolicitante: 'ESTUDIANTE', tipoSolicitud: 'Hijo de trabajador', idConvocatoria: 900002,
      fechaActualizacion: '2026-11-15T10:00:00', estatus: 'PENDIENTE',
      respuestas: [
        { idPregunta: 4, pregunta: 'Observaciones', obligatoria: 'N', tipoPregunta: 'ABIERTA', orden: 4, respuesta: null },
        { idPregunta: 1, pregunta: 'Clave trabajador', obligatoria: 'S', tipoPregunta: 'ABIERTA', orden: 1, respuesta: 'CLAVE-1' },
        { idPregunta: 3, pregunta: 'Parentesco', obligatoria: 'S', tipoPregunta: 'MIXTA', orden: 3, opcion: 'Otro', respuesta: 'Tutor' },
      ],
      historial: [{ estatus: 'PENDIENTE', estatusNombre: 'Pendiente', fecha: '2026-11-15T10:00:00', administrador: null }],
      deduccion: null,
    },
    {
      idSolicitud: 102, solicitante: 'F2026A002', nombreSolicitante: 'Emilio Rojas',
      tipoSolicitante: 'ASPIRANTE', tipoSolicitud: 'Hijo de homologado', idConvocatoria: 900002,
      fechaActualizacion: '2026-11-16T10:00:00', estatus: 'AUTORIZADO',
      respuestas: [],
      historial: [{ estatus: 'AUTORIZADO', estatusNombre: 'Autorizado', fecha: '2026-11-16T10:00:00', administrador: 'SA01', comentario: 'OK' }],
      deduccion: { idDeduccion: 55, montoPago: 1900, montoDeduccion: 650, montoFinal: 1250, estatus: 'AUTORIZADO' },
    },
    {
      idSolicitud: 103, solicitante: '21281185', nombreSolicitante: 'Fernanda Castillo',
      tipoSolicitante: 'ESTUDIANTE', tipoSolicitud: 'Hijo de trabajador', idConvocatoria: 900002,
      fechaActualizacion: '2026-11-17T10:00:00', estatus: 'CANCELADO',
      respuestas: [],
      historial: [{ estatus: 'CANCELADO', estatusNombre: 'Cancelado', fecha: '2026-11-17T10:00:00', administrador: 'SA02' }],
      deduccion: { idDeduccion: 56, montoPago: 1600, montoDeduccion: 500, montoFinal: 1100, estatus: 'CANCELADO' },
    },
  ];

  let retenerAprobacion = false;
  let resolverAprobacion;
  let fallarDecision = false;
  const srvAdmin = (m, u, h, c) => {
    if (u === '/api/admin/convocatorias') return { status: 200, body: { convocatorias: convs } };
    if (u.startsWith('/api/solicitudes/estadisticas')) {
      return { status: 200, body: { total: 3, pendiente: 1, autorizado: 1, rechazado: 0, cancelado: 1, aplicado: 0, retirado: 0 } };
    }
    if (u.startsWith('/api/solicitudes?')) return { status: 200, body: solicitudesBase };
    if (u === '/api/solicitudes') return { status: 200, body: solicitudesBase };
    const det = u.match(/^\/api\/solicitudes\/(\d+)$/);
    if (det && m === 'GET') {
      const s = solicitudesBase.find((x) => x.idSolicitud === Number(det[1]));
      return s ? { status: 200, body: s } : { status: 404, body: { error: 'No existe' } };
    }
    if (m === 'PUT' && /^\/api\/solicitudes\/\d+\/(aprobar|rechazar)$/.test(u)) {
      if (fallarDecision) return { status: 503, body: { error: 'No fue posible registrar la decisión.' } };
      if (retenerAprobacion && u.endsWith('/aprobar')) return new Promise(resolve => { resolverAprobacion = resolve; });
      return { status: 200, body: { ok: true } };
    }
    if (m === 'PUT' && /^\/api\/deducciones\/\d+\/(cancelar|aplicar)$/.test(u)) {
      return { status: 200, body: { ok: true } };
    }
    if (m === 'POST' && u === '/api/notificaciones') {
      if (c.idSolicitud === 101) return { status: 422, body: { mensaje: 'La solicitud no tiene un correo disponible.' } };
      return { status: 204, body: null };
    }
    return null;
  };

  let t = await crear('panel-admin.html', { servidor: srvAdmin });
  let { doc, w, reqs } = t;
  await espera(() => doc.querySelectorAll('#tabla-solicitudes tbody tr').length === 3);
  ok(txt(doc.getElementById('stat-total')) === '3' && txt(doc.getElementById('stat-pendiente')) === '1', 'estadisticas renderizadas');
  ok(doc.querySelector('#tabla-solicitudes img[src="x"]') === null && w.xssTab === undefined, 'XSS en tabla escapado');

  const selEstatus = doc.getElementById('filtro-estatus');
  selEstatus.value = '6';
  selEstatus.dispatchEvent(new w.Event('change', { bubbles: true }));
  await espera(() => reqs.some((r) => r.url.includes('estatus=6')));
  ok(true, 'combo de estatus "Retiradas" consulta estatus=6');
  selEstatus.value = 'todos';
  selEstatus.dispatchEvent(new w.Event('change', { bubbles: true }));
  await espera(() => { const u = reqs[reqs.length - 1].url; return /\/api\/solicitudes(\?|$)/.test(u) && !u.includes('estatus='); });
  ok(true, 'combo de estatus "Todas" consulta sin filtro de estatus');

  doc.querySelector('#tabla-solicitudes th[data-col="idSolicitud"]').click();
  doc.querySelector('#tabla-solicitudes th[data-col="idSolicitud"]').click();
  ok(txt(doc.querySelector('#tabla-solicitudes tbody tr td')) === '103', 'ordenamiento descendente por folio funciona');

  doc.querySelector('button[data-accion="respuestas"][data-id="101"]').click();
  await espera(() => doc.getElementById('modal-respuestas').classList.contains('activo'));
  const respTxt = txt(doc.getElementById('lista-respuestas'));
  ok(respTxt.indexOf('Clave trabajador') < respTxt.indexOf('Parentesco')
    && respTxt.includes('Otro')
    && respTxt.includes('Especificación: Tutor')
    && respTxt.includes('Sin respuesta'), 'modal respuestas ordena y muestra MIXTA y opcional vacia');
  const numeros = [...doc.querySelectorAll('#lista-respuestas .resp-num')].map((n) => txt(n));
  ok(numeros.join(',') === '1,2,3', 'modal respuestas numera las preguntas en orden');
  ok(txt(doc.getElementById('resp-resumen-texto')) === '2 de 3 preguntas respondidas'
    && doc.getElementById('resp-alerta-faltantes').hidden === true
    && txt(doc.getElementById('resp-cnt-sin-respuesta')) === '1', 'modal respuestas resume avance y conteos');
  doc.querySelector('#modal-respuestas [data-resp-filtro="sin-respuesta"]').click();
  const visibles = [...doc.querySelectorAll('#lista-respuestas .resp-item')].filter((li) => !li.hidden);
  ok(visibles.length === 1 && txt(visibles[0]).includes('Observaciones'), 'filtro "Sin respuesta" muestra solo preguntas vacias');
  doc.querySelector('#modal-respuestas [data-modal-cerrar="modal-respuestas"]').click();

  const abrirDetalle = async id => {
    await espera(() => doc.getElementById('area-decision').getAttribute('aria-busy') !== 'true');
    doc.querySelector(`button[data-accion="detalle"][data-id="${id}"]`).click();
    await espera(() => doc.getElementById('modal-detalle').classList.contains('activo')
      && txt(doc.getElementById('det-folio')) === String(id));
  };
  const comentar = valor => {
    const campo = doc.getElementById('comentario-correccion');
    campo.value = valor;
    campo.dispatchEvent(new w.Event('input', { bubbles: true }));
  };
  const terminarDecision = () => espera(() => doc.getElementById('area-decision').getAttribute('aria-busy') === 'false');
  const escrituras = () => reqs.filter(r => r.metodo === 'PUT' || r.metodo === 'POST');

  await abrirDetalle(101);
  ok(doc.querySelectorAll('#editor-decision-correo textarea').length === 1
    && !doc.getElementById('agregar-comentario') && !doc.getElementById('form-notificacion')
    && doc.getElementById('confirmar-decision-correo')
    && !doc.getElementById('btn-aplicar-deduccion'), 'modal conserva las acciones existentes, sin acción Aplicar ni aviso manual');
  ok(!doc.getElementById('area-decision').hidden && !doc.getElementById('comentario-correccion').disabled
    && doc.getElementById('vista-previa-correo').hidden
    && doc.getElementById('editor-decision-correo').hidden,
  'al abrir la solicitud solo se muestran las acciones y la vista previa permanece oculta');
  doc.getElementById('btn-rechazar').click();
  ok(!reqs.some(r => r.url.endsWith('/rechazar'))
    && !doc.getElementById('editor-decision-correo').hidden
    && doc.getElementById('comentario-correccion').required
    && txt(doc.getElementById('comentario-etiqueta')) === 'Motivo del rechazo'
    && !doc.getElementById('vista-previa-correo').hidden,
  'rechazar abre el editor y exige el motivo antes de llamar a la API');
  doc.getElementById('confirmar-decision-correo').click();
  ok(!reqs.some(r => r.url.endsWith('/rechazar'))
    && doc.getElementById('comentario-correccion').getAttribute('aria-invalid') === 'true',
  'rechazar sin motivo no llama a la API y muestra la validación');
  comentar('  Falta documento <script>window.xssCorreo=1</script>\nAdjuntelo de nuevo.  ');
  ok(txt(doc.getElementById('correo-comentario')).includes('<script>')
    && !doc.querySelector('#correo-comentario script') && w.xssCorreo === undefined,
  'la vista previa refleja el comentario como texto seguro');
  doc.getElementById('confirmar-decision-correo').click();
  await terminarDecision();
  const putRech = reqs.filter(r => r.url === '/api/solicitudes/101/rechazar');
  ok(putRech.length === 1 && putRech[0].headers['X-CSRF-TOKEN'] === 'tok-adm-1'
    && putRech[0].cuerpo.comentario === 'Falta documento <script>window.xssCorreo=1</script>\nAdjuntelo de nuevo.',
  'un clic rechaza con CSRF y el comentario completo, sin confirmacion extra');

  await abrirDetalle(101);
  doc.getElementById('btn-rechazar').click();
  doc.getElementById('btn-cancelar-decision').click();
  ok(doc.getElementById('modal-detalle').classList.contains('activo')
    && doc.getElementById('editor-decision-correo').hidden
    && doc.getElementById('vista-previa-correo').hidden
    && !doc.querySelector('.decision-acciones').hidden,
  'cancelar rechazo regresa a las acciones sin cerrar el modal');
  doc.getElementById('btn-aprobar').click();
  ok(txt(doc.getElementById('titulo-decision-correo')) === 'Confirmar autorización'
    && txt(doc.getElementById('correo-estado')) === 'Autorizado'
    && !doc.getElementById('vista-previa-correo').hidden,
  'aceptar muestra únicamente la confirmación y la vista previa de autorización');
  doc.getElementById('btn-cancelar-decision').click();
  ok(doc.getElementById('modal-detalle').classList.contains('activo')
    && doc.getElementById('editor-decision-correo').hidden
    && doc.getElementById('vista-previa-correo').hidden
    && !doc.querySelector('.decision-acciones').hidden,
  'cancelar autorización regresa a las acciones sin cerrar el modal');
  retenerAprobacion = true;
  doc.getElementById('btn-aprobar').click();
  doc.getElementById('confirmar-decision-correo').click();
  doc.getElementById('confirmar-decision-correo').click();
  doc.getElementById('btn-rechazar').click();
  await espera(() => typeof resolverAprobacion === 'function');
  ok(reqs.filter(r => r.url === '/api/solicitudes/101/aprobar').length === 1
    && doc.getElementById('btn-aprobar').disabled && doc.getElementById('btn-rechazar').disabled
    && doc.getElementById('comentario-correccion').disabled,
  'doble clic y acciones cruzadas quedan bloqueados mientras se guarda');
  resolverAprobacion({ status: 200, body: { ok: true } });
  retenerAprobacion = false;
  await terminarDecision();
  const sinComentario = reqs.find(r => r.url === '/api/solicitudes/101/aprobar');
  ok(sinComentario.cuerpo.comentario === null && sinComentario.headers['X-CSRF-TOKEN'] === 'tok-adm-1',
    'aceptar sin comentario envia null y mantiene CSRF');
  ok(txt(doc.getElementById('alerta-bandeja')).includes('envío automático'),
    'confirma la decision y el inicio del aviso sin asegurar su entrega final');

  await abrirDetalle(101);
  doc.getElementById('btn-aprobar').click();
  comentar('  Documentacion revisada  ');
  doc.getElementById('confirmar-decision-correo').click();
  await terminarDecision();
  const aceptaciones = reqs.filter(r => r.url === '/api/solicitudes/101/aprobar');
  ok(aceptaciones.length === 2 && aceptaciones[1].cuerpo.comentario === 'Documentacion revisada',
    'aceptar con comentario usa el mismo campo y el endpoint automatico');

  await abrirDetalle(101);
  doc.getElementById('btn-aprobar').click();
  comentar('Comentario que debe conservarse');
  fallarDecision = true;
  doc.getElementById('confirmar-decision-correo').click();
  await terminarDecision();
  ok(doc.getElementById('modal-detalle').classList.contains('activo')
    && doc.getElementById('comentario-correccion').value === 'Comentario que debe conservarse'
    && !doc.getElementById('btn-aprobar').disabled && !doc.getElementById('comentario-correccion').disabled
    && txt(doc.getElementById('alerta-decision')).includes('No fue posible'),
  'un fallo de guardado conserva el comentario, muestra el error y permite reintentar');
  fallarDecision = false;
  doc.getElementById('btn-aprobar').click();
  comentar('x'.repeat(501));
  const antesDelLimite = escrituras().length;
  doc.getElementById('confirmar-decision-correo').click();
  ok(escrituras().length === antesDelLimite && txt(doc.getElementById('alerta-decision')).includes('500'),
    'un comentario demasiado largo se rechaza antes de modificar Oracle');
  comentar('á'.repeat(251));
  doc.getElementById('confirmar-decision-correo').click();
  ok(escrituras().length === antesDelLimite
    && doc.getElementById('comentario-correccion').value === 'á'.repeat(251)
    && txt(doc.getElementById('alerta-decision')).includes('acentos'),
    'el limite respeta el almacenamiento UTF-8 de Oracle y conserva el texto con acentos');
  doc.querySelector('#modal-detalle [data-cerrar-detalle]').click();

  const primerCaso = solicitudesBase[0];
  primerCaso.estatus = 'RECHAZADO';
  primerCaso.historial = [
    { estatus: 'RECHAZADO', fecha: '2026-11-20T10:00:00', comentario: 'Motivo vigente <b>sin HTML</b>' },
    { estatus: 'RECHAZADO', fecha: '2026-11-18T10:00:00', comentario: 'Motivo anterior' },
  ];
  const antesDeConsultar = escrituras().length;
  await abrirDetalle(101);
  ok(doc.getElementById('area-decision').hidden && doc.getElementById('vista-previa-correo').hidden
    && escrituras().length === antesDeConsultar,
  'una solicitud ya rechazada no habilita decisiones ni muestra una vista previa');
  doc.querySelector('#modal-detalle [data-cerrar-detalle]').click();
  primerCaso.estatus = 'APLICADO';
  primerCaso.historial = [{ estatus: 'APLICADO', fecha: '2026-11-20T10:00:00', comentario: 'Deduccion aplicada' }];
  await abrirDetalle(101);
  ok(doc.getElementById('area-decision').hidden && doc.getElementById('vista-previa-correo').hidden
    && escrituras().length === antesDeConsultar,
  'una solicitud aplicada no habilita decisiones ni muestra una vista previa');
  doc.querySelector('#modal-detalle [data-cerrar-detalle]').click();
  primerCaso.estatus = 'PENDIENTE';

  await abrirDetalle(102);
  ok(doc.getElementById('comentario-correccion').value === ''
    && txt(doc.getElementById('comentario-contador')) === '0 / 500'
    && doc.getElementById('vista-previa-correo').hidden,
  'al cambiar de solicitud no arrastra el comentario y mantiene la vista previa oculta');
  ok(!doc.getElementById('btn-aplicar-deduccion'), 'panel no muestra el boton Aplicar deduccion');
  doc.getElementById('btn-cancelar-deduccion').click();
  comentar('Cancelada hoy');
  doc.getElementById('confirmar-decision-correo').click();
  await espera(() => reqs.some(r => r.url === '/api/deducciones/55/cancelar'));
  await terminarDecision();
  const putCanConComentario = reqs.find(r => r.url === '/api/deducciones/55/cancelar');
  ok(putCanConComentario.cuerpo.comentario === 'Cancelada hoy'
    && putCanConComentario.headers['X-CSRF-TOKEN'] === 'tok-adm-1',
  'cancelar incluye el comentario opcional y CSRF');
  await abrirDetalle(102);
  doc.getElementById('btn-cancelar-deduccion').click();
  doc.getElementById('confirmar-decision-correo').click();
  await terminarDecision();
  ok(reqs.filter(r => r.url === '/api/deducciones/55/cancelar').pop().cuerpo.comentario === null,
    'cancelar sin comentario conserva el valor opcional');
  await abrirDetalle(103);
  doc.getElementById('btn-reautorizar').click();
  doc.getElementById('confirmar-decision-correo').click();
  await terminarDecision();
  ok(reqs.filter(r => r.url === '/api/solicitudes/103/aprobar').length === 1,
    'reautorizar usa el mismo flujo de aprobación con confirmación');
  ok(!reqs.some(r => r.metodo === 'POST' && r.url === '/api/notificaciones'),
    'ninguna decision dispara un segundo correo mediante el endpoint manual');

  await abrirDetalle(101);
  ok(!doc.getElementById('form-notificacion') && !doc.getElementById('mensaje-notificacion'),
    'el modal no conserva un segundo mecanismo manual de envío');
  ok(t.errores.length === 0, 'panel admin sin errores JS');

  console.log('\n[2] Convocatorias admin (listado, filtros y edicion en <dialog>)');
  const srvConv = (m, u, h, c) => {
    if (u === '/api/admin/convocatorias') return { status: 200, body: { convocatorias: convs } };
    if (m === 'GET' && /^\/api\/admin\/convocatorias\/\d+$/.test(u)) {
      const id = Number(u.split('/').pop());
      return { status: 200, body: convs.find((conv) => conv.idConvocatoria === id) };
    }
    if (m === 'DELETE' && u === '/api/admin/convocatorias/900001') {
      convs.splice(convs.findIndex((conv) => conv.idConvocatoria === 900001), 1);
      return { status: 200, body: { mensaje: 'Convocatoria eliminada correctamente.' } };
    }
    if (m === 'PUT' && u === '/api/admin/convocatorias/900002') {
      return { status: 200, body: { mensaje: 'Convocatoria actualizada correctamente.', huboCambios: true } };
    }
    return null;
  };
  t = await crear('convocatorias-admin.html', { servidor: srvConv });
  ({ doc, w, reqs } = t);
  await espera(() => doc.querySelectorAll('#cuerpoConvocatorias tr').length === 3);
  await espera(() => doc.querySelector('.itt-nav__cuenta-boton'));
  ok(!doc.querySelector('[data-itt-nav]').textContent.includes('Reducción de Monto de Inscripción'),
    'barra no repite el nombre del sistema');
  const cuenta = doc.querySelector('.itt-nav__cuenta-boton');
  ok(cuenta.textContent.includes('Administrador') && !doc.querySelector('.itt-nav__salir'), 'administrador abre su menú desde el botón de cuenta');
  cuenta.click();
  const menuCuenta = doc.querySelector('.itt-nav__cuenta-menu');
  ok(!menuCuenta.hidden && cuenta.getAttribute('aria-expanded') === 'true'
    && menuCuenta.querySelector('.itt-nav__menu-accion').textContent.trim() === 'Cerrar sesión',
  'cerrar sesión aparece sin marco dentro del submenú');
  ok(!doc.querySelector('#cuerpoConvocatorias button[data-accion="eliminar"]'),
    'la tabla ya no ofrece eliminar: solo ver y editar');
  doc.querySelector('button[data-accion="editar"][data-id="900001"]').click();
  await espera(() => doc.getElementById('modalEditarConvocatoria').open
    && doc.getElementById('tituloEditarConvocatoria').textContent.includes('#900001')
    && doc.getElementById('editarPeriodo').textContent !== '—'
    && !doc.getElementById('eliminarEditar').disabled);
  ok(!doc.getElementById('eliminarEditar').disabled,
    'el diálogo de edición ofrece eliminar convocatorias sin solicitudes');
  doc.getElementById('cerrarEditarSuperior').click();
  await espera(() => !doc.getElementById('modalEditarConvocatoria').open);
  doc.querySelector('button[data-accion="editar"][data-id="900003"]').click();
  await espera(() => doc.getElementById('modalEditarConvocatoria').open
    && doc.getElementById('tituloEditarConvocatoria').textContent.includes('#900003')
    && doc.getElementById('editarPeriodo').textContent !== '—'
    && !doc.getElementById('eliminarEditar').disabled);
  ok(!doc.getElementById('eliminarEditar').disabled,
    'el historial de cambios ya no bloquea la eliminación');
  doc.getElementById('cerrarEditarSuperior').click();
  await espera(() => !doc.getElementById('modalEditarConvocatoria').open);
  doc.querySelector('button[data-accion="editar"][data-id="900001"]').click();
  await espera(() => doc.getElementById('modalEditarConvocatoria').open
    && doc.getElementById('tituloEditarConvocatoria').textContent.includes('#900001')
    && !doc.getElementById('eliminarEditar').disabled);
  doc.getElementById('eliminarEditar').click();
  ok(doc.getElementById('modalEliminarConvocatoria').open, 'solicita confirmación antes de eliminar');
  doc.getElementById('confirmarEliminar').click();
  await espera(() => reqs.some((r) => r.metodo === 'DELETE' && r.url === '/api/admin/convocatorias/900001'));
  const deleteConv = reqs.find((r) => r.metodo === 'DELETE' && r.url === '/api/admin/convocatorias/900001');
  ok(deleteConv.headers['X-CSRF-TOKEN'] === 'tok-adm-1', 'eliminación usa DELETE protegido por CSRF');
  await espera(() => doc.querySelectorAll('#cuerpoConvocatorias tr').length === 2);
  ok(txt(doc.getElementById('exitoListado')).includes('eliminada correctamente'), 'el listado informa la eliminación');
  doc.getElementById('filtroEstado').value = 'ACTIVA';
  doc.getElementById('filtroEstado').dispatchEvent(new w.Event('change'));
  ok(doc.querySelectorAll('#cuerpoConvocatorias tr').length === 1, 'filtro por estado ACTIVA filtra tabla');
  doc.querySelector('button[data-accion="editar"][data-id="900002"]').click();
  await espera(() => doc.getElementById('modalEditarConvocatoria').open && !doc.getElementById('guardarEditar').disabled);
  ok(doc.getElementById('editarInicio').value === '01/11/2026', 'edición presenta fechas en formato DD/MM/AAAA');
  ok(doc.querySelectorAll('#modalEditarConvocatoria .campo-fecha').length === 4
    && !!doc.querySelector('#modalEditarConvocatoria .campo-fecha-picker'),
  'los campos de fecha de la edición ofrecen calendario');
  ok(doc.getElementById('eliminarEditar').disabled,
    'no permite eliminar convocatorias con solicitudes');
  doc.getElementById('editarTrabajador').value = '550';
  doc.getElementById('formEditarConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await espera(() => reqs.some((r) => r.metodo === 'PUT' && r.url === '/api/admin/convocatorias/900002'));
  const putConv = reqs.find((r) => r.metodo === 'PUT' && r.url === '/api/admin/convocatorias/900002');
  ok(putConv.cuerpo.montoTrabajador === 550 && putConv.headers['X-CSRF-TOKEN'] === 'tok-adm-1', 'edicion envia PUT con CSRF y monto nuevo');
  ok(putConv.cuerpo.fechaInicio === '2026-11-01', 'edición conserva fechas ISO al enviarlas al backend');

  console.log('\n[3] Crear convocatoria: validaciones y alta');
  t = await crear('convocatorias-crear-editar.html', {
    servidor: (m, u, h, c) => (m === 'POST' && u === '/api/admin/convocatorias'
      ? { status: 201, body: { idConvocatoria: 900010, mensaje: 'Convocatoria creada correctamente.' } }
      : null),
  });
  ({ doc, w, reqs } = t);
  await espera(() => !doc.getElementById('btnGuardarConvocatoria').disabled);
  const calendarioInicio = doc.querySelector('#fechaInicio').parentNode.querySelector('.campo-fecha-picker');
  calendarioInicio.value = '2027-08-10';
  calendarioInicio.dispatchEvent(new w.Event('change', { bubbles: true }));
  ok(doc.getElementById('fechaInicio').value === '10/08/2027',
    'el calendario escribe la fecha elegida en formato DD/MM/AAAA');
  doc.getElementById('periodo').value = '1';
  doc.getElementById('anio').value = '2027';
  doc.getElementById('fechaInicio').value = '10/08/2027';
  doc.getElementById('fechaFin').value = '05/08/2027';
  doc.getElementById('fechaAutorizacion').value = '20/08/2027';
  doc.getElementById('fechaAplicacion').value = '30/08/2027';
  doc.getElementById('montoInterno').value = '500';
  doc.getElementById('montoHomologado').value = '650';
  doc.getElementById('fechaInicio').value = '31/02/2027';
  doc.getElementById('formConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  ok(txt(doc.getElementById('alertaValidacion')).includes('fechas válidas'), 'rechaza fechas imposibles');

  doc.getElementById('fechaInicio').value = '10/08/2027';
  doc.getElementById('formConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  ok(txt(doc.getElementById('alertaValidacion')).includes('Orden de fechas inválido'), 'rechaza orden de fechas invalido');

  doc.getElementById('fechaFin').value = '15/08/2027';
  doc.getElementById('montoInterno').value = '500.123';
  doc.getElementById('formConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  const postsAlta = () => reqs.filter((r) => r.metodo === 'POST' && r.url === '/api/admin/convocatorias');
  ok(txt(doc.getElementById('alertaValidacion')).includes('tener como máximo dos decimales')
    && postsAlta().length === 0, 'rechaza montos con mas de 2 decimales sin POST');

  const montoInterno = doc.getElementById('montoInterno');
  montoInterno.value = '100000000';
  montoInterno.dispatchEvent(new w.Event('input', { bubbles: true }));
  doc.getElementById('formConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  ok(montoInterno.value === '100000000'
    && txt(doc.getElementById('alertaValidacion')).includes('menor a 100,000,000')
    && postsAlta().length === 0, 'rechaza el monto fuera de rango sin recortarlo ni enviar POST');

  montoInterno.value = '10000';
  montoInterno.dispatchEvent(new w.Event('input', { bubbles: true }));
  doc.getElementById('montoHomologado').value = '99999999.99';
  doc.getElementById('montoHomologado').dispatchEvent(new w.Event('input', { bubbles: true }));
  doc.getElementById('formConvocatoria').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await espera(() => txt(doc.getElementById('alertaValidacion')).includes('900010'));
  const postConv = reqs.find((r) => r.metodo === 'POST' && r.url === '/api/admin/convocatorias');
  ok(postConv && postConv.cuerpo.montoTrabajador === 10000 && postConv.cuerpo.montoHomologado === 99999999.99
    && postConv.headers['X-CSRF-TOKEN'] === 'tok-adm-1', 'alta envía montos completos con el mismo límite que edición y con CSRF');
  const btnGuardar = doc.getElementById('btnGuardarConvocatoria');
  ok(!btnGuardar.disabled && txt(btnGuardar) === 'Guardar convocatoria'
    && !!btnGuardar.querySelector('.fa-floppy-disk'), 'restablece el botón y su ícono después de guardar');
  ok(postConv.cuerpo.fechaInicio === '2027-08-10' && postConv.cuerpo.fechaFin === '2027-08-15', 'alta convierte DD/MM/AAAA a ISO para el backend');

  console.log('\n[4] Historial de convocatorias y aislamiento de roles');
  const histData = [
    {
      idHistorialConvocatoria: 7, idConvocatoria: 900002, idAdministrador: 'SA01', administradorNombre: 'Juan Ramirez',
      fechaRegistro: '2026-11-18T11:00:00',
      inicioAnterior: '2026-11-01', finAnterior: '2026-11-25', autorizacionAnterior: '2026-12-10', aplicacionAnterior: '2026-12-20',
      inicioNuevo: '2026-11-01', finNuevo: '2026-11-30', autorizacionNueva: '2026-12-10', aplicacionNueva: '2026-12-20',
    },
  ];
  t = await crear('historial-convocatorias.html', {
    servidor: (m, u) => {
      if (u === '/api/admin/convocatorias') return { status: 200, body: { convocatorias: convs } };
      if (u === '/api/admin/convocatorias/900002/historial') return { status: 200, body: histData };
      if (u === '/api/admin/convocatorias/900002/historial-montos') return { status: 200, body: [] };
      return null;
    },
  });
  ({ doc, w } = t);
  await espera(() => doc.querySelectorAll('#tabla-historial tbody button[data-historial-id]').length === 1);
  const filtroDesde = doc.getElementById('filtro-desde');
  filtroDesde.value = '19/11/2026';
  filtroDesde.dispatchEvent(new w.Event('change', { bubbles: true }));
  ok(!doc.querySelector('#tabla-historial tbody button[data-historial-id]'), 'fecha inicial posterior excluye el cambio');
  filtroDesde.value = '18/11/2026';
  filtroDesde.dispatchEvent(new w.Event('change', { bubbles: true }));
  ok(!!doc.querySelector('#tabla-historial tbody button[data-historial-id="7"]'), 'fecha inicial igual incluye el cambio');
  ok(txt(doc.querySelector('#resumen-fechas .hc-fecha-valor')) === '01/11/2026', 'historial muestra fechas vigentes como DD/MM/AAAA');
  ok(doc.getElementById('filtro-desde').placeholder === 'dd/mm/aaaa', 'filtros del historial indican formato DD/MM/AAAA');
  doc.querySelector('#tabla-historial tbody button[data-historial-id="7"]').click();
  ok(doc.getElementById('modal-cambio').classList.contains('activo')
    && txt(doc.getElementById('cambio-comparativa')).includes('+5 días'), 'historial abre comparativa con diferencia de dias');

  t = await crear('panel-admin.html', {
    sesion: { authenticated: true, role: 'STUDENT', identity: '21281181', home: '/solicitante/panel-estatus.html', csrfToken: 'x' },
  });
  await new Promise((r) => setTimeout(r, 120));
  ok(!t.reqs.some((r) => r.url === '/api/solicitudes')
    && t.errores.some((e) => /navigation|Not implemented/i.test(e)), 'STUDENT no accede al panel administrativo');

  console.log('\n==== ' + (total - fallos) + ' de ' + total + ' verificaciones correctas ====');
  process.exit(fallos ? 1 : 0);
})().catch((e) => {
  console.error('ERROR DE LA PRUEBA:', e);
  process.exit(2);
});
