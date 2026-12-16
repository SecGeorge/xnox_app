import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';

/// Validaciones del alta de socio y del cobro de su membresía. Son las mismas
/// del panel web (FormMiembro.vue, RealizarPago.vue, SelectorComprobante.vue,
/// medioPago.js), en el mismo orden, con los mismos mensajes. El backend
/// vuelve a comprobar lo importante (código repetido, plan, género, asesor).
///
/// Cada función devuelve el mensaje de error o null si está bien.
class ValidacionesRegistro {
  ValidacionesRegistro._();

  static const campoObligatorio = 'Debes colocar este campo.';

  /// Paso 1 (datos personales): código, nombre, apellidos, teléfono y género
  /// son obligatorios; el asesor solo si el rol lo exige.
  static Map<String, String> datosPersonales(
    FormularioMiembro f, {
    required bool asesorObligatorio,
  }) {
    final errores = <String, String>{};
    void exigir(String campo, String valor) {
      if (valor.trim().isEmpty) errores[campo] = campoObligatorio;
    }

    exigir('codigo', f.codigo);
    exigir('nombre', f.nombre);
    exigir('apellidoPaterno', f.apellidoPaterno);
    exigir('apellidoMaterno', f.apellidoMaterno);
    exigir('telefono', f.telefono);
    if (f.genero != 'M' && f.genero != 'F') {
      errores['genero'] = campoObligatorio;
    }
    if (asesorObligatorio && f.asesorClienteId == null) {
      errores['asesor'] = 'Elige el asesor del cliente.';
    }
    return errores;
  }

  /// Foto: menos de 5 MB, como `reglaImagen` del web.
  static String? foto(int bytes) =>
      bytes < 5000000 ? null : 'La foto debe pesar menos de 5 MB!';

  /// ¿El código ya está tomado? Solo deja pasar a un socio con la membresía
  /// vencida (el backend lo reutiliza para renovarle).
  static String? codigoRegistrado(CodigoExistente? existente) {
    if (existente == null || existente.esRenovable) return null;
    return existente.mensaje.isEmpty
        ? 'Este código ya está registrado'
        : existente.mensaje;
  }

  /// N° de operación: solo si el rol lo pide y el medio no es efectivo.
  static bool requiereOperacion({
    required bool rolPideOperacion,
    required String? nombreTipoPago,
  }) =>
      rolPideOperacion &&
      nombreTipoPago != null &&
      !nombreTipoPago.toLowerCase().contains('efectivo');

  static String? numeroOperacion({
    required bool rolPideOperacion,
    required String? nombreTipoPago,
    required String numero,
  }) {
    if (!requiereOperacion(
      rolPideOperacion: rolPideOperacion,
      nombreTipoPago: nombreTipoPago,
    )) {
      return null;
    }
    if (numero.trim().isEmpty) {
      return 'Ingresa el N° de operación del pago con $nombreTipoPago';
    }
    return null;
  }

  /// Lo que viaja al backend: null si no se pide o está vacío; máx. 50.
  static String? numeroOperacionPayload({
    required bool rolPideOperacion,
    required String? nombreTipoPago,
    required String numero,
  }) {
    if (!requiereOperacion(
      rolPideOperacion: rolPideOperacion,
      nombreTipoPago: nombreTipoPago,
    )) {
      return null;
    }
    final n = numero.trim();
    if (n.isEmpty) return null;
    return n.length > 50 ? n.substring(0, 50) : n;
  }

  /// `validarPago()` de RealizarPago.vue (sin el modo "solo clases"). Con
  /// [modoFuturo] el inicio debe ser posterior al fin de la membresía actual
  /// ([fechaFinActual]) o, si no se conoce, a [hoy].
  static String? pago({
    required MembresiaVenta? membresia,
    required int? tipoPagoId,
    required String? errorOperacion,
    required double? montoTotal,
    required double montoInicial,
    required bool cobrarMatricula,
    required double montoMatricula,
    required double pagoMatricula,
    required String? fechaInicio,
    required String? fechaLimitePago,
    bool modoFuturo = false,
    String? fechaFinActual,
    String? hoy,
  }) {
    if (membresia == null) return 'Selecciona una membresía';
    if (tipoPagoId == null) return 'Elige el tipo de pago';
    if (errorOperacion != null) return errorOperacion;
    if (montoTotal == null || montoTotal <= 0) {
      return 'El monto total debe ser mayor que 0';
    }
    final minimo = membresia.precioMinimo;
    if (minimo != null && montoTotal < minimo) {
      return 'El precio mínimo autorizado de este plan es S/ '
          '${minimo.toStringAsFixed(2)}. No se puede cobrar menos.';
    }
    if (montoInicial < 0) return 'El monto inicial no puede ser negativo';
    if (montoInicial > montoTotal) {
      return 'El monto inicial no puede ser mayor que el monto total';
    }
    if (cobrarMatricula && !(montoMatricula > 0)) {
      return 'El monto de la matrícula debe ser mayor que 0';
    }
    if (cobrarMatricula &&
        (pagoMatricula < 0 || pagoMatricula > montoMatricula)) {
      return 'Lo que paga hoy de matrícula no puede superar su monto';
    }
    if (fechaInicio == null || fechaInicio.isEmpty) {
      return 'Elige la fecha de inicio de la membresía';
    }
    if (modoFuturo) {
      final limite = fechaFinActual ?? hoy ?? '';
      if (fechaInicio.compareTo(limite) <= 0) {
        return 'La fecha de inicio debe ser posterior al fin de la membresía actual'
            '${fechaFinActual != null ? ' (${_corta(fechaFinActual)})' : ''}.';
      }
    }
    if (deuda(montoTotal, montoInicial) > 0 &&
        (fechaLimitePago == null || fechaLimitePago.isEmpty)) {
      return 'La fecha límite de pago es obligatoria.';
    }
    return null;
  }

  static String _corta(String iso) {
    final p = iso.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
  }

  static double deuda(double? total, double inicial) {
    final d = (total ?? 0) - inicial;
    return d > 0 ? double.parse(d.toStringAsFixed(2)) : 0;
  }

  /// `validarAcompanantes()`: todos elegidos, ninguno es quien paga, sin repetir.
  static String? acompanantes(List<int?> elegidos, int pagadorId) {
    if (elegidos.isEmpty) return null;
    if (elegidos.any((a) => a == null)) {
      return elegidos.length > 1
          ? 'Elige a todos los acompañantes de la promoción'
          : 'Elige al acompañante que entra con este pago';
    }
    if (elegidos.contains(pagadorId)) {
      return 'El acompañante no puede ser la misma persona que paga';
    }
    if (elegidos.toSet().length != elegidos.length) {
      return 'No repitas al mismo acompañante';
    }
    return null;
  }

  /// Grupo fijo del plan de disciplina: obligatorio y con cupo. Los avisos
  /// (edad/género) no bloquean: se confirman aparte.
  static String? grupo({
    required bool hayGrupos,
    required int? grupoId,
    required EstadoGrupo? estado,
  }) {
    if (!hayGrupos) return null;
    if (grupoId == null) return 'Elige a qué grupo entra el socio';
    if (estado?.lleno ?? false) {
      return 'Ese grupo está lleno. Elige otro o aumenta sus cupos en Clases.';
    }
    return null;
  }

  /// `SelectorComprobante.construir()`: la factura exige RUC y razón social.
  static String? comprobante(DatosComprobante c) {
    if (!c.esFactura) return null;
    if (c.ruc.length != 11) return 'La factura requiere un RUC de 11 dígitos';
    if (c.razonSocial.trim().isEmpty) {
      return 'La factura requiere la razón social';
    }
    return null;
  }

  /// `VendidoPor.construir()`. Devuelve los campos extra del payload, `{}` si
  /// la venta queda como dice la regla, o null si falta el motivo (no cobrar).
  static Map<String, dynamic>? asesorVenta({
    required int? usuarioId,
    required int? asesorCrm,
    required int? elegido,
    required bool puedeCambiar,
    required String motivo,
  }) {
    final bloqueado =
        asesorCrm != null && asesorCrm != usuarioId && !puedeCambiar;
    if (bloqueado) return const {};
    final regla = asesorCrm ?? usuarioId;
    final quien = elegido ?? usuarioId;
    if (quien == regla) return const {};
    final pideMotivo = asesorCrm != null && quien != asesorCrm;
    if (pideMotivo && motivo.trim().isEmpty) return null;
    return {
      'asesor_usuario_id': quien,
      'asesor_motivo': motivo.trim().isEmpty ? null : motivo.trim(),
    };
  }
}
