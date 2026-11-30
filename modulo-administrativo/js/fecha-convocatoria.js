'use strict';

(function (global) {
  function aISO(valor) {
    const partes = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(String(valor || '').trim());
    if (!partes) return null;

    const dia = Number(partes[1]);
    const mes = Number(partes[2]);
    const anio = Number(partes[3]);
    if (anio < 1000 || mes < 1 || mes > 12 || dia < 1) return null;

    const fecha = new Date(Date.UTC(anio, mes - 1, dia));
    if (fecha.getUTCFullYear() !== anio
        || fecha.getUTCMonth() !== mes - 1
        || fecha.getUTCDate() !== dia) {
      return null;
    }

    return `${partes[3]}-${partes[2]}-${partes[1]}`;
  }

  function desdeISO(valor) {
    const partes = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(valor || '').slice(0, 10));
    if (!partes) return '';
    const formato = `${partes[3]}/${partes[2]}/${partes[1]}`;
    return aISO(formato) ? formato : '';
  }

  function aplicarMascara(input) {
    input.addEventListener('input', () => {
      const digitos = input.value.replace(/\D/g, '').slice(0, 8);
      if (digitos.length > 4) {
        input.value = `${digitos.slice(0, 2)}/${digitos.slice(2, 4)}/${digitos.slice(4)}`;
      } else if (digitos.length > 2) {
        input.value = `${digitos.slice(0, 2)}/${digitos.slice(2)}`;
      } else {
        input.value = digitos;
      }
    });
  }

  /**
   * Agrega un boton de calendario junto al campo de texto dd/mm/aaaa.
   * El selector nativo se mantiene oculto y sincroniza el texto al elegir un dia.
   */
  function agregarCalendario(input) {
    if (input.dataset.calendarioListo === 'true' || !input.parentNode) return;
    input.dataset.calendarioListo = 'true';

    const contenedor = document.createElement('div');
    contenedor.className = 'campo-fecha';
    input.parentNode.insertBefore(contenedor, input);
    contenedor.appendChild(input);

    const boton = document.createElement('button');
    boton.type = 'button';
    boton.className = 'campo-fecha-boton';
    boton.title = 'Abrir calendario';
    boton.setAttribute('aria-label', 'Abrir calendario');

    const icono = document.createElement('i');
    icono.className = 'fa-regular fa-calendar-days';
    icono.setAttribute('aria-hidden', 'true');
    boton.appendChild(icono);

    const selector = document.createElement('input');
    selector.type = 'date';
    selector.className = 'campo-fecha-picker';
    selector.tabIndex = -1;
    selector.setAttribute('aria-hidden', 'true');

    const sincronizar = () => {
      const iso = aISO(input.value);
      selector.value = iso || '';
    };

    selector.addEventListener('change', () => {
      const valor = desdeISO(selector.value);
      if (!valor) return;
      input.value = valor;
      input.dispatchEvent(new Event('input', { bubbles: true }));
      input.dispatchEvent(new Event('change', { bubbles: true }));
    });

    boton.addEventListener('click', () => {
      if (boton.disabled) return;
      sincronizar();
      if (typeof selector.showPicker === 'function') {
        try {
          selector.showPicker();
          return;
        } catch (error) {
          // Si el navegador bloquea showPicker se intenta con el foco.
        }
      }
      selector.focus();
    });

    input.addEventListener('change', sincronizar);
    input.addEventListener('blur', sincronizar);

    contenedor.appendChild(boton);
    contenedor.appendChild(selector);
  }

  global.FechaConvocatoria = Object.freeze({ aISO, desdeISO });

  document.querySelectorAll('[data-fecha-ddmmaaaa]').forEach((input) => {
    aplicarMascara(input);
    agregarCalendario(input);
  });
})(window);
