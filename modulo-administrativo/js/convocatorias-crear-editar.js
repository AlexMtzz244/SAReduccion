'use strict';

(function () {
  if (!document.body || document.body.id !== 'pagina-convocatorias-admin') return;

  function mostrarAlerta(mensaje, tipo = 'danger') {
    const alerta = document.getElementById('alertaValidacion');
    if (!alerta) return;

    const tiposPermitidos = ['success', 'danger', 'warning', 'info'];
    const tipoSeguro = tiposPermitidos.includes(tipo) ? tipo : 'danger';

    alerta.className = `alert alert-${tipoSeguro} mt-3 mb-2 small`;
    alerta.textContent = mensaje;
    alerta.classList.remove('d-none');

    alerta.setAttribute(
      'role',
      tipoSeguro === 'danger' ? 'alert' : 'status'
    );

    alerta.scrollIntoView({
      behavior: 'smooth',
      block: 'nearest',
    });
  }

  // >>> MÉTODO DE REFERENCIA (BUSCAR CON Ctrl+F): function ocultarAlerta() <<<
  function ocultarAlerta() {
    const alerta = document.getElementById('alertaValidacion');
    if (alerta) alerta.classList.add('d-none');
  }

  /* ─────────────────────────────────────────────────────────────────────────
     VALIDACIÓN ESTRICTA DE FECHAS + ADVERTENCIA DE PLAZO PROLONGADO (Equipo 4)
     1. Bloqueo estricto:
        - Duración máxima de 1 año (365 días entre inicio y límite de aplicación).
        - Periodo 1 (Agosto - Diciembre): 01/08/anio al 31/12/anio.
        - Periodo 2 (Enero - Junio)     : 01/01/anio al 30/06/anio.
     2. Advertencia preventiva (no bloquea, muestra aviso amarillo y confirma):
        - Periodo 1: si Límite de aplicación pasa del 31/08/anio (pagos en agosto).
        - Periodo 2: si Límite de aplicación pasa del 31/01/anio (pagos en enero).
  ───────────────────────────────────────────────────────────────────────── */
  function diasEntreISO(inicioISO, finISO) {
    const [a1, m1, d1] = inicioISO.split('-').map(Number);
    const [a2, m2, d2] = finISO.split('-').map(Number);
    const msInicio = Date.UTC(a1, m1 - 1, d1);
    const msFin = Date.UTC(a2, m2 - 1, d2);
    return Math.round((msFin - msInicio) / 86400000);
  }

  function validarCoherenciaYDuracionFechas(periodo, anio, fechas) {
    const {
      fechaInicio,
      fechaFin,
      fechaAutorizacion,
      fechaAplicacion,
    } = fechas;

    if (diasEntreISO(fechaInicio, fechaAplicacion) > 365) {
      return 'La convocatoria no puede durar más de un año (máximo 365 días entre el inicio de solicitudes y el límite de aplicación).';
    }

    let rangoInicio;
    let rangoFin;
    let etiquetaPeriodo;
    let rangoLegible;

    if (periodo === 1) {
      rangoInicio = `${anio}-08-01`;
      rangoFin = `${anio}-12-31`;
      etiquetaPeriodo = `Agosto - Diciembre ${anio}`;
      rangoLegible = `01/08/${anio} al 31/12/${anio}`;
    } else if (periodo === 2) {
      rangoInicio = `${anio}-01-01`;
      rangoFin = `${anio}-06-30`;
      etiquetaPeriodo = `Enero - Junio ${anio}`;
      rangoLegible = `01/01/${anio} al 30/06/${anio}`;
    } else {
      return 'Seleccione un periodo académico válido.';
    }

    const listaFechas = [
      { nombre: 'Inicio de solicitudes', valor: fechaInicio },
      { nombre: 'Fin de solicitudes', valor: fechaFin },
      { nombre: 'Límite de autorización', valor: fechaAutorizacion },
      { nombre: 'Límite de aplicación', valor: fechaAplicacion },
    ];

    const fueraDeRango = listaFechas
      .filter((f) => f.valor < rangoInicio || f.valor > rangoFin)
      .map((f) => f.nombre);

    if (fueraDeRango.length > 0) {
      return `Fechas fuera del periodo ${etiquetaPeriodo} (${rangoLegible}). Revise: ${fueraDeRango.join(', ')}.`;
    }

    return null;
  }

  function obtenerContenedorAdvertenciaPlazo() {
    let aviso = document.getElementById('alertaAdvertenciaPlazo');
    if (aviso) return aviso;

    const filaMontos = document.getElementById('filaMontosIniciales');
    if (!filaMontos || !filaMontos.parentNode) return null;

    aviso = document.createElement('div');
    aviso.id = 'alertaAdvertenciaPlazo';
    aviso.className = 'alert alert-warning d-none mt-2 mb-3 small';
    aviso.setAttribute('role', 'status');
    aviso.setAttribute('aria-live', 'polite');
    filaMontos.parentNode.insertBefore(aviso, filaMontos);
    return aviso;
  }

  function ocultarAdvertenciaPlazo() {
    const aviso = document.getElementById('alertaAdvertenciaPlazo');
    if (!aviso) return;
    aviso.replaceChildren();
    aviso.classList.add('d-none');
  }

  function evaluarAdvertenciaPlazoProlongado(periodo, anio, fechas) {
    if (![1, 2].includes(periodo) || !Number.isInteger(anio) || anio < 2000 || anio > 2200) {
      return null;
    }

    const { fechaInicio, fechaAplicacion } = fechas;
    if (!fechaAplicacion) return null;

    const config = periodo === 1
      ? {
          etiqueta: `Agosto - Diciembre ${anio}`,
          mesPago: 'agosto',
          finMesPago: `${anio}-08-31`,
          finSemestre: `${anio}-12-31`,
        }
      : {
          etiqueta: `Enero - Junio ${anio}`,
          mesPago: 'enero',
          finMesPago: `${anio}-01-31`,
          finSemestre: `${anio}-06-30`,
        };

    // Solo advierte si la fecha cae dentro del semestre pero rebasa el mes habitual de pagos.
    if (fechaAplicacion > config.finMesPago && fechaAplicacion <= config.finSemestre) {
      const detalleDias = (fechaInicio && fechaInicio <= fechaAplicacion)
        ? ` (duración aproximada de ${diasEntreISO(fechaInicio, fechaAplicacion) + 1} días)`
        : '';

      return `La fecha límite de aplicación supera el mes de ${config.mesPago}${detalleDias}. En el periodo ${config.etiqueta}, los pagos de inscripción/reinscripción se realizan normalmente en ${config.mesPago}, por lo que extender tanto la convocatoria podría no tener sentido operativo.`;
    }

    return null;
  }

  function renderizarAdvertenciaPlazo(mensaje) {
    const aviso = obtenerContenedorAdvertenciaPlazo();
    if (!aviso) return;

    if (!mensaje) {
      ocultarAdvertenciaPlazo();
      return;
    }

    const titulo = document.createElement('div');
    titulo.className = 'fw-semibold mb-1';

    const icono = document.createElement('i');
    icono.className = 'fa-solid fa-triangle-exclamation me-1';
    icono.setAttribute('aria-hidden', 'true');
    titulo.appendChild(icono);
    titulo.appendChild(document.createTextNode('Advertencia de plazo prolongado'));

    const cuerpo = document.createElement('div');
    cuerpo.textContent = mensaje;

    const pie = document.createElement('div');
    pie.className = 'mt-1 fw-semibold';
    pie.textContent = '¿Está seguro de que desea alargar tanto la convocatoria? Si es intencional, podrá confirmar al guardar.';

    aviso.replaceChildren(titulo, cuerpo, pie);
    aviso.classList.remove('d-none');
  }

  function actualizarAdvertenciaPlazo() {
    const periodo = Number(document.getElementById('periodo')?.value);
    const anio = Number(document.getElementById('anio')?.value.trim());
    const fechaInicio = FechaConvocatoria.aISO(document.getElementById('fechaInicio')?.value);
    const fechaAplicacion = FechaConvocatoria.aISO(document.getElementById('fechaAplicacion')?.value);

    const advertencia = evaluarAdvertenciaPlazoProlongado(periodo, anio, {
      fechaInicio,
      fechaAplicacion,
    });
    renderizarAdvertenciaPlazo(advertencia);
    return advertencia;
  }

// >>> MÉTODO DE REFERENCIA QUE QUEDA ENCIMA (NO BORRAR, SOLO UBICAR) <<<
  // function restablecerBotonGuardar(btnGuardar, deshabilitado) {
  //   ...
  // }

  // Bloquea signos negativos/notación científica y limita a máximo 4 enteros y 2 decimales (9999.99).
  function limpiarMontoInput(texto) {
    const soloValidos = String(texto || '').replace(/[^0-9.]/g, '');
    const partes = soloValidos.split('.');
    const enteros = partes[0].slice(0, 4);
    if (partes.length === 1) {
      return enteros;
    }
    const decimales = partes.slice(1).join('').slice(0, 2);
    return `${enteros}.${decimales}`;
  }

  ['montoInterno', 'montoHomologado'].forEach((id) => {
    const campo = document.getElementById(id);
    if (!campo) return;

    campo.max = '9999.99';

    campo.addEventListener('keydown', (e) => {
      if (['-', '+', 'e', 'E'].includes(e.key)) {
        e.preventDefault();
      }
    });

    campo.addEventListener('paste', (e) => {
      e.preventDefault();
      const textoPegado = (e.clipboardData || window.clipboardData)?.getData('text') || '';
      campo.value = limpiarMontoInput(textoPegado);
      campo.dispatchEvent(new Event('input', { bubbles: true }));
    });

    campo.addEventListener('input', () => {
      const limpio = limpiarMontoInput(campo.value);
      if (limpio !== campo.value) {
        campo.value = limpio;
      }
    });
  });

  // Evalúa en vivo la advertencia al cambiar periodo, año o fechas.
  ['periodo', 'anio', 'fechaInicio', 'fechaFin', 'fechaAutorizacion', 'fechaAplicacion'].forEach((id) => {
    const campo = document.getElementById(id);
    if (!campo) return;
    campo.addEventListener('input', actualizarAdvertenciaPlazo);
    campo.addEventListener('change', actualizarAdvertenciaPlazo);
  });

  const btnLimpiar = document.getElementById('btnLimpiarConvocatoria');
  if (btnLimpiar) {
    btnLimpiar.addEventListener('click', () => {
      ocultarAlerta();
      ocultarAdvertenciaPlazo();
    });
  }

  const formConvocatoria = document.getElementById('formConvocatoria');
  if (!formConvocatoria) return;

  formConvocatoria.addEventListener('submit', async function (e) {
    e.preventDefault();
    ocultarAlerta();

    const btnGuardar = document.getElementById('btnGuardarConvocatoria');
    if (!btnGuardar || btnGuardar.disabled) return;

    const periodoTexto = document.getElementById('periodo').value;
    const anioTexto = document.getElementById('anio').value.trim();
    const fechaInicioTexto = document.getElementById('fechaInicio').value;
    const fechaFinTexto = document.getElementById('fechaFin').value;
    const fechaAutorizacionTexto = document.getElementById('fechaAutorizacion').value;
    const fechaAplicacionTexto = document.getElementById('fechaAplicacion').value;
    const montoInternoTexto = document.getElementById('montoInterno').value.trim();
    const montoHomologadoTexto = document.getElementById('montoHomologado').value.trim();

    if (!periodoTexto || !anioTexto || !fechaInicioTexto || !fechaFinTexto ||
        !fechaAutorizacionTexto || !fechaAplicacionTexto ||
        !montoInternoTexto || !montoHomologadoTexto) {
      mostrarAlerta('Todos los campos son obligatorios. Complete la información antes de guardar.');
      return;
    }

    const fechaInicio = FechaConvocatoria.aISO(fechaInicioTexto);
    const fechaFin = FechaConvocatoria.aISO(fechaFinTexto);
    const fechaAutorizacion = FechaConvocatoria.aISO(fechaAutorizacionTexto);
    const fechaAplicacion = FechaConvocatoria.aISO(fechaAplicacionTexto);
    if (!fechaInicio || !fechaFin || !fechaAutorizacion || !fechaAplicacion) {
      mostrarAlerta('Use el formato dd/mm/aaaa e ingrese fechas válidas.');
      return;
    }

    const periodo = Number(periodoTexto);
    const anio = Number(anioTexto);
    const montoTrabajador = Number(montoInternoTexto);
    const montoHomologado = Number(montoHomologadoTexto);

    if (![1, 2].includes(periodo)) {
      mostrarAlerta('Seleccione un periodo académico válido.');
      return;
    }

    if (!Number.isInteger(anio) || anio < 2000 || anio > 2200) {
      mostrarAlerta('El año académico debe ser un número entero entre 2000 y 2200.');
      return;
    }

    if (fechaInicio > fechaFin ||
        fechaFin > fechaAutorizacion ||
        fechaAutorizacion > fechaAplicacion) {
      mostrarAlerta(
        'Orden de fechas inválido. Debe cumplirse: Inicio de solicitudes ≤ Fin de solicitudes ≤ Límite de autorización ≤ Límite de aplicación.'
      );
      return;
    }

    // Bloqueo estricto por duración mayor a un año o fechas fuera del periodo académico.
    const errorCoherencia = validarCoherenciaYDuracionFechas(periodo, anio, {
      fechaInicio,
      fechaFin,
      fechaAutorizacion,
      fechaAplicacion,
    });
    if (errorCoherencia) {
      mostrarAlerta(errorCoherencia);
      return;
    }

    const hoy = new Date();
    const fechaHoy = [
      hoy.getFullYear(),
      String(hoy.getMonth() + 1).padStart(2, '0'),
      String(hoy.getDate()).padStart(2, '0'),
    ].join('-');

    if (fechaAutorizacion < fechaHoy) {
      mostrarAlerta('La fecha límite de autorización no puede ser anterior a la fecha actual.');
      return;
    }

// >>> BLOQUE DE REFERENCIA QUE QUEDA ENCIMA (NO BORRAR, SOLO UBICAR) <<<
    // if (fechaAutorizacion < fechaHoy) {
    //   mostrarAlerta('La fecha límite de autorización no puede ser anterior a la fecha actual.');
    //   return;
    // }

    const montos = [
      { nombre: 'Personal interno', valor: montoTrabajador, texto: montoInternoTexto },
      { nombre: 'Personal homologado', valor: montoHomologado, texto: montoHomologadoTexto },
    ];

    for (const monto of montos) {
      if (!Number.isFinite(monto.valor) ||
          monto.valor < 0 ||
          monto.valor >= 10000 ||
          !/^\d{1,4}(\.\d{1,2})?$/.test(monto.texto)) {
        mostrarAlerta(
          `El monto de ${monto.nombre} debe estar entre $0 y $9,999.99 (máximo 4 dígitos enteros y 2 decimales).`
        );
        return;
      }
    }

    for (const monto of montos) {
      if (!Number.isFinite(monto.valor) ||
          monto.valor < 0 ||
          monto.valor >= 100000000 ||
          !/^\d+(\.\d{1,2})?$/.test(monto.texto)) {
        mostrarAlerta(
          `El monto de ${monto.nombre} debe ser positivo o cero, menor a 100,000,000 y tener como máximo dos decimales.`
        );
        return;
      }
    }

    // Advertencia preventiva si el límite de aplicación rebasa el mes habitual de pagos (enero o agosto).
    const advertenciaPlazo = evaluarAdvertenciaPlazoProlongado(periodo, anio, {
      fechaInicio,
      fechaAplicacion,
    });
    renderizarAdvertenciaPlazo(advertenciaPlazo);
    if (advertenciaPlazo) {
      const confirmar = window.confirm(
        `Advertencia de plazo prolongado:\n\n${advertenciaPlazo}\n\n¿Está seguro de que desea alargar tanto la convocatoria y registrarla con estas fechas?`
      );
      if (!confirmar) {
        document.getElementById('alertaAdvertenciaPlazo')?.scrollIntoView({
          behavior: 'smooth',
          block: 'nearest',
        });
        return;
      }
    }

    const datos = {
      periodo,
      anio,
      fechaInicio,
      fechaFin,
      fechaLimiteAutorizacion: fechaAutorizacion,
      fechaLimiteAplicacion: fechaAplicacion,
      montoTrabajador,
      montoHomologado,
    };

    btnGuardar.disabled = true;
    btnGuardar.textContent = 'Guardando convocatoria...';
    let errorSesionInvalida = false;

    try {
      const respuesta = await Http.post('/admin/convocatorias', datos);
      mostrarAlerta(
        `Convocatoria creada correctamente. Identificador: ${respuesta.idConvocatoria}.`,
        'success'
      );
      formConvocatoria.reset();
      ocultarAdvertenciaPlazo();
    } catch (error) {
      errorSesionInvalida = error.status === 401 || error.status === 403;
      if (error.status === 401) {
        mostrarAlerta('Su sesión ha expirado. Inicie sesión nuevamente.');
      } else if (error.status === 403) {
        mostrarAlerta('No tiene autorización para realizar esta operación o la sesión de seguridad ha expirado.');
      } else {
        mostrarAlerta(error.message || 'No fue posible registrar la convocatoria.');
      }
    } finally {
      restablecerBotonGuardar(btnGuardar, errorSesionInvalida);
    }
  });
})();