import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/ventas/dominio/entidades/tipo_pago.dart';

/// Una caja física de la sucursal que el usuario puede usar
/// (`caja.php → listar`, sp_caja_listar_usuario).
class CajaFisica {
  final int id;
  final String codigo;
  final String descripcion;

  const CajaFisica({
    required this.id,
    required this.codigo,
    required this.descripcion,
  });

  String get nombre => descripcion.isNotEmpty
      ? descripcion
      : (codigo.isNotEmpty ? codigo : 'Caja $id');

  factory CajaFisica.fromJson(Map<String, dynamic> j) => CajaFisica(
    id: int.tryParse('${j['id']}') ?? 0,
    codigo: j['codigo']?.toString() ?? '',
    descripcion: j['descripcion']?.toString() ?? '',
  );
}

/// Lo que el web muestra al abrir una caja (`info_apertura`): el turno
/// anterior, el monto que dejó y si la caja ya tiene un turno en curso.
class InfoApertura {
  final double montoPrecargado;
  final String? cajeroAnterior;
  final DateTime? cierreAnterior;
  final double? montoDejado;
  final int? sesionAbiertaId;

  const InfoApertura({
    this.montoPrecargado = 0,
    this.cajeroAnterior,
    this.cierreAnterior,
    this.montoDejado,
    this.sesionAbiertaId,
  });

  factory InfoApertura.fromJson(Map<String, dynamic> d) {
    final ant = d['turno_anterior'] is Map
        ? Map<String, dynamic>.from(d['turno_anterior'])
        : null;
    final abierta = d['sesion_abierta'] is Map
        ? Map<String, dynamic>.from(d['sesion_abierta'])
        : null;
    final nombre = ant?['cajero_nombre']?.toString().trim() ?? '';
    return InfoApertura(
      montoPrecargado: double.tryParse('${d['monto_precargado']}') ?? 0,
      cajeroAnterior: ant == null
          ? null
          : (nombre.isNotEmpty ? nombre : ant['cajero']?.toString()),
      cierreAnterior: DateTime.tryParse('${ant?['fecha_cierre'] ?? ''}'),
      montoDejado: double.tryParse('${ant?['monto_dejado'] ?? ''}'),
      sesionAbiertaId: int.tryParse('${abierta?['id'] ?? ''}'),
    );
  }
}

/// Apertura de caja con los mismos endpoints que la pantalla Caja del web
/// (AperturaCaja.vue). No hay nada propio de la app en el backend.
class RepositorioCaja {
  final HttpService _http;

  RepositorioCaja([HttpService? http]) : _http = http ?? HttpService();

  static const _ruta = 'caja.php';

  /// Avisa que se abrió una caja, para que la tarjeta del inicio se
  /// actualice aunque la apertura haya sido desde un cobro.
  static final aperturas = ValueNotifier<int>(0);

  Future<(int, int?)> _sesion() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      int.tryParse(prefs.getString('idSucursal') ?? '') ?? 0,
      int.tryParse(prefs.getString('idUsuario') ?? ''),
    );
  }

  String? _error(dynamic r) {
    if (r is! Map) return 'No se pudo conectar con el servidor';
    if (r['sin_conexion'] == true) return 'Sin conexión a internet';
    if (r['error'] != null) return r['error'].toString();
    if (r['warning'] == true) return r['mensaje']?.toString() ?? 'No se pudo completar';
    return null;
  }

  /// Cajas activas de la sucursal que este usuario puede usar.
  Future<List<CajaFisica>> cajas() async {
    final (sucursal, usuario) = await _sesion();
    final r = await _http.obtenerConDatos({
      'metodo': 'listar',
      'sucursal_id': sucursal,
      'usuario_id': usuario,
    }, _ruta);
    final error = _error(r);
    if (error != null) throw Exception(error);
    final lista = r['datos'];
    if (lista is! List) return const [];
    return lista
        .whereType<Map>()
        .map((e) => CajaFisica.fromJson(Map<String, dynamic>.from(e)))
        .where((c) => c.id > 0)
        .toList();
  }

  /// Turnos abiertos en la sucursal que este usuario puede usar.
  Future<List<SesionCaja>> abiertas() async {
    final (sucursal, usuario) = await _sesion();
    final r = await _http.obtenerConDatos({
      'metodo': 'sesiones_abiertas',
      'sucursal_id': sucursal,
      'usuario_id': usuario,
    }, _ruta);
    final error = _error(r);
    if (error != null) throw Exception(error);
    final lista = r['datos'];
    if (lista is! List) return const [];
    return lista
        .whereType<Map>()
        .map((e) => SesionCaja.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => s.id > 0)
        .toList();
  }

  Future<InfoApertura> infoApertura(int cajaId) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'info_apertura',
      'caja_id': cajaId,
    }, _ruta);
    final error = _error(r);
    if (error != null) throw Exception(error);
    return r['datos'] is Map
        ? InfoApertura.fromJson(Map<String, dynamic>.from(r['datos']))
        : const InfoApertura();
  }

  /// Abre el turno. Devuelve el id de la sesión de caja creada.
  Future<int?> abrir({
    required int cajaId,
    required double montoInicial,
    String? observacion,
  }) async {
    final (sucursal, usuario) = await _sesion();
    final r = await _http.registrar({
      'metodo': 'abrir',
      'caja': {
        'caja_id': cajaId,
        'sucursal_id': sucursal,
        'usuario_id': usuario,
        'monto_inicial': montoInicial,
        'observacion': (observacion ?? '').trim().isEmpty
            ? null
            : observacion!.trim(),
      },
    }, _ruta);
    final error = _error(r);
    if (error != null) throw Exception(error);
    if (r['success'] != true) {
      throw Exception(r['mensaje']?.toString() ?? 'No se pudo abrir la caja');
    }
    aperturas.value++;
    return int.tryParse('${r['caja_sesion_id'] ?? ''}');
  }
}
