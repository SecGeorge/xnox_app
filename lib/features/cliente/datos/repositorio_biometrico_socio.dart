import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';

/// Un equipo biométrico de la sede en el que el socio puede registrarse.
class EquipoSocio {
  final int id;
  final String nombre;
  final bool enLinea;

  /// El equipo tiene cámara (si no, solo huella).
  final bool aceptaRostro;

  /// El socio tiene contrato en la sede: sin él, el equipo no lo acepta.
  final bool conContrato;
  final bool tieneHuella;
  final bool tieneRostro;

  const EquipoSocio({
    required this.id,
    required this.nombre,
    required this.enLinea,
    required this.aceptaRostro,
    required this.conContrato,
    required this.tieneHuella,
    required this.tieneRostro,
  });

  static bool _si(dynamic v) => v == true || v.toString() == '1';

  factory EquipoSocio.fromJson(Map<String, dynamic> j) => EquipoSocio(
    id: int.tryParse(j['id']?.toString() ?? '') ?? 0,
    nombre: (j['nombre'] ?? 'Equipo').toString(),
    enLinea: _si(j['en_linea']),
    aceptaRostro: j['rostro'] != false,
    conContrato: _si(j['con_contrato']),
    tieneHuella: _si(j['tiene_huella']),
    tieneRostro: _si(j['tiene_rostro']),
  );
}

/// Lo que el gimnasio deja hacer al socio con el biométrico.
class OpcionesBiometricoSocio {
  /// El administrador lo permite en esta sucursal (Configuración del web).
  final bool permitido;
  final List<EquipoSocio> equipos;

  const OpcionesBiometricoSocio({
    required this.permitido,
    this.equipos = const [],
  });

  static const negado = OpcionesBiometricoSocio(permitido: false);
}

/// El socio registra su propia huella o rostro (`biometrico.php`). El backend
/// toma al socio de la sesión y comprueba que su sucursal lo permita: aquí
/// nunca se envía el miembro.
class RepositorioBiometricoSocio {
  RepositorioBiometricoSocio([HttpService? http]) : _http = http ?? HttpService();

  final HttpService _http;
  static const _ruta = 'biometrico.php';

  Future<int?> _sucursal() async {
    final prefs = await SharedPreferences.getInstance();
    return int.tryParse(prefs.getString('idSucursal') ?? '');
  }

  Future<OpcionesBiometricoSocio> opciones() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'socio_equipos',
      'sucursal_id': await _sucursal(),
    }, _ruta);
    if (r is! Map || r['permitido'] != true) {
      return OpcionesBiometricoSocio.negado;
    }
    final lista = r['equipos'];
    return OpcionesBiometricoSocio(
      permitido: true,
      equipos: lista is List
          ? lista
                .whereType<Map>()
                .map((e) => EquipoSocio.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
    );
  }

  /// Pide al equipo que capture la huella o el rostro. Devuelve el error, o
  /// null si la orden quedó en cola.
  Future<String?> registrar({
    required EquipoSocio equipo,
    required bool rostro,
  }) async {
    final fallo = 'No se pudo pedir ${rostro ? 'el rostro' : 'la huella'}';
    final r = await _http.registrar({
      'metodo': 'socio_enrolar',
      'sucursal_id': await _sucursal(),
      'dispositivo_id': equipo.id,
      'tipo': rostro ? 'rostro' : 'huella',
    }, _ruta);
    if (r is Map && r['error'] != null) return r['error'].toString();
    if (r is List && r.isNotEmpty && r.first is Map) {
      return (r.first as Map)['voit_exito'].toString() == '1' ? null : fallo;
    }
    return fallo;
  }
}
