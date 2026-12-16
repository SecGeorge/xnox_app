/// Registro que un cliente hizo solo (QR de recepción o la app) y que espera
/// que el personal confirme su pago. Viene de autoregistro.php `listar`.
class RegistroPendiente {
  final int id;
  final String documento;
  final String nombre;
  final String apellidoPaterno;
  final String apellidoMaterno;
  final String telefono;
  final String? foto;
  final String plan;
  final double total;
  final double montoMatricula;
  final String fechaInicio;

  /// comprobante | persona | recepcion
  final String formaPago;
  final String? tipoPago;
  final String? numeroOperacion;
  final String? comprobanteImg;
  final String? pagadoA;
  final String? nota;
  final int horasPendiente;
  final int horasAlerta;
  final String? matriculaSocio;
  final String? finSocio;

  const RegistroPendiente({
    required this.id,
    required this.documento,
    required this.nombre,
    required this.apellidoPaterno,
    required this.apellidoMaterno,
    required this.telefono,
    required this.foto,
    required this.plan,
    required this.total,
    required this.montoMatricula,
    required this.fechaInicio,
    required this.formaPago,
    required this.tipoPago,
    required this.numeroOperacion,
    required this.comprobanteImg,
    required this.pagadoA,
    required this.nota,
    required this.horasPendiente,
    required this.horasAlerta,
    required this.matriculaSocio,
    required this.finSocio,
  });

  String get nombreCompleto =>
      [nombre, apellidoPaterno, apellidoMaterno].where((p) => p.trim().isNotEmpty).join(' ');

  String get iniciales {
    final a = nombre.isNotEmpty ? nombre[0] : '';
    final b = apellidoPaterno.isNotEmpty ? apellidoPaterno[0] : '';
    return (a + b).toUpperCase();
  }

  /// Pasó el tiempo límite de la sede sin confirmar.
  bool get vencido => horasPendiente >= horasAlerta;

  bool get yaEsSocio => matriculaSocio != null && matriculaSocio!.isNotEmpty;

  String get textoForma {
    switch (formaPago) {
      case 'comprobante':
        return 'Pagó por ${tipoPago ?? 'Yape/transferencia'} y subió el comprobante';
      case 'persona':
        final medio = (tipoPago != null && !tipoPago!.toLowerCase().contains('efectivo')) ? ' ($tipoPago)' : '';
        return 'Dice que pagó en persona${pagadoA != null && pagadoA!.isNotEmpty ? ' a $pagadoA' : ''}$medio';
      default:
        return 'Pagará en recepción';
    }
  }

  String get textoHace {
    if (horasPendiente < 1) return 'hace un momento';
    if (horasPendiente < 48) return 'hace $horasPendiente h';
    return 'hace ${horasPendiente ~/ 24} días';
  }

  static String? _texto(dynamic v) {
    final t = v?.toString().trim() ?? '';
    return t.isEmpty ? null : t;
  }

  factory RegistroPendiente.fromJson(Map<String, dynamic> j) => RegistroPendiente(
        id: int.tryParse('${j['id']}') ?? 0,
        documento: '${j['documento'] ?? ''}',
        nombre: '${j['nombre'] ?? ''}',
        apellidoPaterno: '${j['apellido_paterno'] ?? ''}',
        apellidoMaterno: '${j['apellido_materno'] ?? ''}',
        telefono: '${j['telefono'] ?? ''}',
        foto: _texto(j['foto']),
        plan: '${j['plan_nombre'] ?? ''}',
        total: double.tryParse('${j['total']}') ?? 0,
        montoMatricula: double.tryParse('${j['monto_matricula']}') ?? 0,
        fechaInicio: '${j['fecha_inicio'] ?? ''}',
        formaPago: '${j['forma_pago'] ?? ''}',
        tipoPago: _texto(j['tipo_pago']),
        numeroOperacion: _texto(j['numero_operacion']),
        comprobanteImg: _texto(j['comprobante_img']),
        pagadoA: _texto(j['pagado_a_nombre']),
        nota: _texto(j['nota']),
        horasPendiente: int.tryParse('${j['horas_pendiente']}') ?? 0,
        horasAlerta: int.tryParse('${j['horas_alerta']}') ?? 24,
        matriculaSocio: _texto(j['miembro_existente_matricula']),
        finSocio: _texto(j['miembro_existente_fin']),
      );
}

/// Lo que autoregistro.php `preparar` devuelve para abrir el cobro llenado.
class CobroAutoregistro {
  final int autoregistroId;
  final int miembroId;
  final String matricula;
  final bool miembroNuevo;
  final int membresiaId;
  final String fechaInicio;
  final int? tipoPagoId;
  final String? numeroOperacion;

  const CobroAutoregistro({
    required this.autoregistroId,
    required this.miembroId,
    required this.matricula,
    required this.miembroNuevo,
    required this.membresiaId,
    required this.fechaInicio,
    required this.tipoPagoId,
    required this.numeroOperacion,
  });

  factory CobroAutoregistro.fromJson(Map<String, dynamic> j) {
    final c = Map<String, dynamic>.from(j['cobro'] as Map? ?? const {});
    final op = c['numero_operacion']?.toString().trim() ?? '';
    return CobroAutoregistro(
      autoregistroId: int.tryParse('${c['autoregistro_id']}') ?? 0,
      miembroId: int.tryParse('${j['miembro_id']}') ?? 0,
      matricula: '${j['matricula'] ?? ''}',
      miembroNuevo: j['miembro_nuevo'] == true,
      membresiaId: int.tryParse('${c['membresia_id']}') ?? 0,
      fechaInicio: '${c['fecha_inicio'] ?? ''}',
      tipoPagoId: int.tryParse('${c['tipo_pago_id']}'),
      numeroOperacion: op.isEmpty ? null : op,
    );
  }
}
