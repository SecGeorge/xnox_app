import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';

/// Estados posibles de un miembro del club/gimnasio.
enum EstadoMiembro {
  activo,
  deudor,
  moroso,
  vencido;

  String get etiqueta {
    switch (this) {
      case EstadoMiembro.activo:
        return 'Activo';
      case EstadoMiembro.deudor:
        return 'Deudor';
      case EstadoMiembro.moroso:
        return 'Moroso';
      case EstadoMiembro.vencido:
        return 'Vencido';
    }
  }

  Color get color {
    switch (this) {
      case EstadoMiembro.activo:
        return AppColores.activo;
      case EstadoMiembro.deudor:
        return AppColores.deudor;
      case EstadoMiembro.moroso:
        return AppColores.moroso;
      case EstadoMiembro.vencido:
        return AppColores.vencido;
    }
  }

  static EstadoMiembro desdeTexto(String? valor) {
    switch (valor?.toLowerCase()) {
      case 'activo':
        return EstadoMiembro.activo;
      case 'deudor':
        return EstadoMiembro.deudor;
      case 'moroso':
        return EstadoMiembro.moroso;
      case 'vencido':
        return EstadoMiembro.vencido;
      default:
        return EstadoMiembro.activo;
    }
  }
}

class Miembro {
  final int? id;
  final String nombre;
  final String documento;
  final String plan;
  final EstadoMiembro estado;

  /// Texto exacto del estado (ACTIVO, DEUDOR, MOROSO, VENCIDO, SIN MEMBRESÍA),
  /// replicando la lógica del panel web.
  final String etiquetaEstado;
  final DateTime? fechaVencimiento;
  final double saldoPendiente;

  /// Ruta de la foto tal como la guarda el backend (`miembros.imagen`).
  final String imagen;
  final String telefono;

  /// Matrícula del socio (va en el cobro de la membresía).
  final String matricula;

  /// Contrato vigente o último (null = nunca tuvo membresía).
  final int? contratoId;

  /// `estado_membresia` del backend: 0 sin membresía, 5 activo, 6 deudor, 7 vencido.
  final int estadoMembresia;

  Miembro({
    this.id,
    required this.nombre,
    required this.documento,
    required this.plan,
    required this.estado,
    String? etiquetaEstado,
    this.fechaVencimiento,
    this.saldoPendiente = 0,
    this.imagen = '',
    this.telefono = '',
    this.matricula = '',
    this.contratoId,
    this.estadoMembresia = 0,
  }) : etiquetaEstado = etiquetaEstado ?? estado.etiqueta;

  bool get sinMembresia => etiquetaEstado == 'SIN MEMBRESÍA';

  /// "Realizar pago" del web: sin deuda y vencido o sin membresía.
  bool get puedeRenovar =>
      saldoPendiente == 0 && (estadoMembresia == 0 || estadoMembresia == 7);

  /// "Registrar contrato futuro" del web: tiene contrato y no debe. El nuevo
  /// arranca cuando termina el actual.
  bool get puedeContratoFuturo =>
      contratoId != null && saldoPendiente == 0 && !puedeRenovar;

  /// Iniciales para el avatar.
  String get iniciales => inicialesDe(nombre);

  static String inicialesDe(String nombre) {
    if (nombre.trim().isEmpty) return '?';
    final partes = nombre.trim().split(RegExp(r'\s+'));
    if (partes.length == 1) return partes.first.characters.first.toUpperCase();
    return (partes.first.characters.first + partes.last.characters.first)
        .toUpperCase();
  }

  /// Construye un miembro a partir de una fila del endpoint `buscar`.
  /// Deriva el estado igual que el panel web (estado_membresia + deuda).
  factory Miembro.fromJson(Map<String, dynamic> json) {
    final nombreCompleto =
        [json['nombre'], json['apellidoPaterno'], json['apellidoMaterno']]
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .map((e) => e.toString().trim())
            .join(' ')
            .trim();

    final estadoNum =
        int.tryParse(json['estado_membresia']?.toString() ?? '0') ?? 0;
    final debe = double.tryParse(json['debe']?.toString() ?? '0') ?? 0;
    final fechaFin = DateTime.tryParse(json['fecha_fin']?.toString() ?? '');
    final fechaLimiteNueva = DateTime.tryParse(
      json['fecha_limite_nueva']?.toString() ?? '',
    );
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);

    EstadoMiembro estado;
    String etiqueta;
    final esMorosoPorFecha =
        debe > 0 && fechaLimiteNueva != null && fechaLimiteNueva.isBefore(hoy);

    if (estadoNum == 0) {
      estado = EstadoMiembro.vencido;
      etiqueta = 'SIN MEMBRESÍA';
    } else if ((estadoNum == 7 && debe > 0) || esMorosoPorFecha) {
      estado = EstadoMiembro.moroso;
      etiqueta = 'MOROSO';
    } else if (estadoNum == 5) {
      estado = EstadoMiembro.activo;
      etiqueta = 'ACTIVO';
    } else if (estadoNum == 6) {
      estado = EstadoMiembro.deudor;
      etiqueta = 'DEUDOR';
    } else if (estadoNum == 7) {
      estado = EstadoMiembro.vencido;
      etiqueta = 'VENCIDO';
    } else {
      estado = EstadoMiembro.vencido;
      etiqueta = 'DESCONOCIDO';
    }

    final membresia = json['membresia']?.toString().trim() ?? '';

    return Miembro(
      id: json['id'] != null ? int.tryParse(json['id'].toString()) : null,
      nombre: nombreCompleto.isEmpty ? 'Sin nombre' : nombreCompleto,
      documento: json['codigo']?.toString() ?? '',
      plan: (membresia.isEmpty || membresia == 'SIN CONTRATO')
          ? 'Sin membresía'
          : membresia,
      estado: estado,
      etiquetaEstado: etiqueta,
      fechaVencimiento: fechaFin,
      saldoPendiente: debe,
      imagen: json['imagen']?.toString() ?? '',
      telefono: json['telefono']?.toString() ?? '',
      matricula: json['matricula']?.toString() ?? '',
      contratoId: int.tryParse(json['contrato_id']?.toString() ?? ''),
      estadoMembresia: estadoNum,
    );
  }
}

/// Fila de los reportes "Próximos a vencer" y "Vencidos a recuperar"
/// (`reportes.php`). [dias] son los que faltan para vencer o los que lleva
/// vencido, según el reporte.
class MiembroAlerta {
  final int miembroId;
  final String nombre;
  final String codigo;
  final String telefono;
  final String membresia;
  final DateTime? fechaFin;
  final int dias;
  final double deuda;

  const MiembroAlerta({
    required this.miembroId,
    required this.nombre,
    required this.codigo,
    required this.telefono,
    required this.membresia,
    required this.fechaFin,
    required this.dias,
    required this.deuda,
  });

  String get iniciales => Miembro.inicialesDe(nombre);

  factory MiembroAlerta.fromJson(Map<String, dynamic> json, String campoDias) {
    return MiembroAlerta(
      miembroId: int.tryParse(json['miembro_id']?.toString() ?? '') ?? 0,
      nombre: (json['nombreCompleto']?.toString() ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      codigo: json['codigo']?.toString() ?? '',
      telefono: json['telefono']?.toString() ?? '',
      membresia: json['membresia']?.toString() ?? '',
      fechaFin: DateTime.tryParse(json['fecha_fin']?.toString() ?? ''),
      dias: int.tryParse(json[campoDias]?.toString() ?? '') ?? 0,
      deuda: double.tryParse(json['deuda']?.toString() ?? '') ?? 0,
    );
  }
}
