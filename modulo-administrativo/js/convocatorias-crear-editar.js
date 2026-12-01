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

  function ocultarAlerta() {
    const alerta = document.getElementById('alertaValidacion');
    if (alerta) alerta.classList.add('d-none');
  }

  /* ─────────────────────────────────────────────────────────────────────────
     ADVERTENCIA DE COHERENCIA DE FECHAS CON EL PERIODO ACADEMICO (Equipo 4)
     Regla preventiva (no bloqueante):
       - Periodo 1 (Agosto - Diciembre): lo habitual es abrir la convocatoria
         antes de agosto del mismo año, previo al inicio de clases y al pago.
       - Periodo 2 (Enero - Junio): lo habitual es abrir la convocatoria en los
         meses previos (fin del año anterior), antes de enero.
     Si las fechas caen ya iniciado/concluido el semestre o demasiado alejadas,
     muestra una alerta amarilla en vivo y solicita confirmación antes de enviar.
  ───────────────────────────────────────────────────────────────────────── */
  function obtenerVentanaPeriodo(periodo, anio) {
    if (periodo === 1) {
      return {
        nombre: `Agosto - Diciembre ${anio}`,
        inicioSemestre: `${anio}-08-01`,
        finMesInicio: `${anio}-08-31`,
        finSemestre: `${anio}-12-31`,
        limiteAnticipacion: `${anio}-03-01`,
      };
    }
    if (periodo === 2) {
      return {
        nombre: `Enero - Junio ${anio}`,
        inicioSemestre: `${anio}-01-01`,
        finMesInicio: `${anio}-01-31`,
        finSemestre: `${anio}-06-30`,
        limiteAnticipacion: `${anio - 1}-08-01`,
      };
    }
    return null;
  }

  function evaluarCoherenciaFechas(periodo, anio, fechas) {
    const advertencias = [];
    if (![1, 2].includes(periodo) || !Number.isInteger(anio) || anio < 2000 || anio > 2200) {
      return advertencias;
    }

    const ventana = obtenerVentanaPeriodo(periodo, anio);
    if (!ventana) return advertencias;

    const { fechaInicio, fechaFin, fechaAplicacion } = fechas;

    if (fechaInicio) {
      if (fechaInicio >= ventana.inicioSemestre && fechaInicio <= ventana.finSemestre) {
        advertencias.push(
          `La fecha de inicio de solicitudes cae dentro del periodo ${ventana.nombre}, cuando las clases ya iniciaron y normalmente ya pasó el periodo de pago de inscripción/reinscripción.`
        );
      } else if (fechaInicio > ventana.finSemestre) {
        advertencias.push(
          `La fecha de inicio de solicitudes es posterior a la conclusión del periodo ${ventana.nombre}.`
        );
      } else if (fechaInicio < ventana.limiteAnticipacion) {
        advertencias.push(
          `La fecha de inicio de solicitudes es demasiado anterior al periodo ${ventana.nombre}. Verifique que el periodo y el año académico correspondan.`
        );
      }
    }

    if (fechaFin && fechaInicio && fechaInicio < ventana.inicioSemestre && fechaFin > ventana.finMesInicio) {
      advertencias.push(
        `El cierre de solicitudes se extiende más allá del primer mes del periodo ${ventana.nombre}, cuando las clases y el periodo habitual de pago ya habrán iniciado.`
      );
    }

    if (fechaAplicacion && fechaAplicacion > ventana.finSemestre) {
      advertencias.push(
        `La fecha límite de aplicación rebasa la conclusión del periodo ${ventana.nombre}.`
      );
    }

    return advertencias;
  }

  function ocultarAdvertenciaCoherencia() {
    const aviso = document.getElementById('alertaCoherenciaFechas');
    if (!aviso) return;
    aviso.replaceChildren();
    aviso.classList.add('d-none');
  }

  function renderizarAdvertenciaCoherencia(advertencias) {
    const aviso = document.getElementById('alertaCoherenciaFechas');
    if (!aviso) return;

    if (!advertencias.length) {
      ocultarAdvertenciaCoherencia();
      return;
    }

    const encabezado = document.createElement('div');
    encabezado.className = 'fw-semibold mb-1';

    const icono = document.createElement('i');
    icono.className = 'fa-solid fa-triangle-exclamation me-1';
    icono.setAttribute('aria-hidden', 'true');
    encabezado.appendChild(icono);
    encabezado.appendChild(
      document.createTextNode('Advertencia de coherencia con el periodo académico:')
    );

    const lista = document.createElement('ul');
    lista.className = 'mb-1 ps-3';
    advertencias.forEach((texto) => {
      const item = document.createElement('li');
      item.textContent = texto;
      lista.appendChild(item);
    });

    const pie = document.createElement('div');
    pie.className = 'small mb-0';
    pie.textContent =
      'Este aviso es preventivo: revise si el periodo, el año y las fechas son correctos antes de guardar.';

    aviso.replaceChildren(encabezado, lista, pie);
    aviso.classList.remove('d-none');
  }

  function actualizarAdvertenciaCoherencia() {
    const periodo = Number(document.getElementById('periodo')?.value);
    const anio = Number(document.getElementById('anio')?.value.trim());
    const fechaInicio = FechaConvocatoria.aISO(document.getElementById('fechaInicio')?.value);
    const fechaFin = FechaConvocatoria.aISO(document.getElementById('fechaFin')?.value);
    const fechaAplicacion = FechaConvocatoria.aISO(document.getElementById('fechaAplicacion')?.value);

    if (![1, 2].includes(periodo) || !Number.isInteger(anio) || (!fechaInicio && !fechaFin && !fechaAplicacion)) {
      ocultarAdvertenciaCoherencia();
      return [];
    }

    const advertencias = evaluarCoherenciaFechas(periodo, anio, {
      fechaInicio,
      fechaFin,
      fechaAplicacion,
    });
    renderizarAdvertenciaCoherencia(advertencias);
    return advertencias;
  }

  function restablecerBotonGuardar(btnGuardar, deshabilitado) {
    if (!btnGuardar) return;
    btnGuardar.disabled = deshabilitado;
    const icono = document.createElement('i');
    icono.className = 'fa-solid fa-floppy-disk';
    icono.setAttribute('aria-hidden', 'true');
    btnGuardar.replaceChildren(icono, document.createTextNode(' Guardar convocatoria'));
  }

  // Equipo 4: evalúa la coherencia en vivo al cambiar periodo, año o cualquier fecha.
  ['periodo', 'anio', 'fechaInicio', 'fechaFin', 'fechaAutorizacion', 'fechaAplicacion'].forEach((id) => {
    const campo = document.getElementById(id);
    if (!campo) return;
    campo.addEventListener('input', actualizarAdvertenciaCoherencia);
    campo.addEventListener('change', actualizarAdvertenciaCoherencia);
  });

  const btnLimpiar = document.getElementById('btnLimpiarConvocatoria');
  if (btnLimpiar) {
    btnLimpiar.addEventListener('click', () => {
      ocultarAlerta();
      ocultarAdvertenciaCoherencia();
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

    const montos = [
      { nombre: 'Personal interno', valor: montoTrabajador, texto: montoInternoTexto },
      { nombre: 'Personal homologado', valor: montoHomologado, texto: montoHomologadoTexto },
    ];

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

    // Equipo 4: advertencia de coherencia antes de enviar (no bloquea, pide confirmación).
    const advertenciasCoherencia = evaluarCoherenciaFechas(periodo, anio, {
      fechaInicio,
      fechaFin,
      fechaAplicacion,
    });
    renderizarAdvertenciaCoherencia(advertenciasCoherencia);
    if (advertenciasCoherencia.length > 0) {
      const resumen = advertenciasCoherencia.map((msg) => `• ${msg}`).join('\n');
      const confirmar = window.confirm(
        `Advertencia de coherencia de fechas:\n\n${resumen}\n\n¿Desea registrar la convocatoria de todas formas?`
      );
      if (!confirmar) {
        document.getElementById('alertaCoherenciaFechas')?.scrollIntoView({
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
      ocultarAdvertenciaCoherencia();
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