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

  global.FechaConvocatoria = Object.freeze({ aISO, desdeISO });
  document.querySelectorAll('[data-fecha-ddmmaaaa]').forEach(aplicarMascara);
})(window);
