import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/autoregistro/dominio/registro_pendiente.dart';

/// Autorregistro de clientes (autoregistro.php), los mismos endpoints que
/// Clientes › Autorregistro del panel web. Lo del personal exige el token
/// firmado del login (`tokenSesion`): la cookie no llega en el hosting.
class RepositorioAutoregistro {
  final HttpService _http;

  RepositorioAutoregistro([HttpService? http]) : _http = http ?? HttpService();

  static const _ruta = 'autoregistro.php';

  Future<Map<String, dynamic>> _base() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'sucursal_id': int.tryParse(prefs.getString('idSucursal') ?? '') ?? 0,
      'token_sesion': prefs.getString('tokenSesion') ?? '',
    };
  }

  /// Lanza el mensaje del backend si algo falló.
  Future<dynamic> _llamar(Map<String, dynamic> datos) async {
    final r = await _http.obtenerConDatos({...await _base(), ...datos}, _ruta);
    if (r is! Map) throw Exception('No se pudo conectar con el servidor');
    if (r['sin_conexion'] == true) throw Exception('Sin conexión a internet');
    if (r['resultado'] != true) {
      final error = r['error']?.toString() ?? 'No se pudo completar la operación';
      // Sesión iniciada antes de que la app guardara el token
      if (error.contains('sesión venció')) {
        throw Exception('Cierra sesión y vuelve a entrar para usar el autorregistro.');
      }
      throw Exception(error);
    }
    return r;
  }

  /// Pendientes y cuántos pasaron el tiempo límite. Nunca lanza.
  Future<({int total, int vencidos})> contar() async {
    try {
      final r = await _llamar({'metodo': 'contar'});
      return (
        total: int.tryParse('${r['total']}') ?? 0,
        vencidos: int.tryParse('${r['vencidos']}') ?? 0,
      );
    } catch (_) {
      return (total: 0, vencidos: 0);
    }
  }

  Future<List<RegistroPendiente>> pendientes() async {
    final r = await _llamar({'metodo': 'listar', 'estado': 0});
    final lista = r['datos'];
    if (lista is! List) return const [];
    return lista
        .whereType<Map>()
        .map((e) => RegistroPendiente.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Crea a la persona si no existe y devuelve el cobro ya llenado.
  Future<CobroAutoregistro> preparar(int id) async {
    final r = await _llamar({'metodo': 'preparar', 'id': id});
    return CobroAutoregistro.fromJson(Map<String, dynamic>.from(r['datos'] as Map));
  }

  Future<void> descartar(int id, String motivo) async {
    await _llamar({'metodo': 'descartar', 'id': id, 'motivo': motivo});
  }

  /// URL pública de una imagen guardada por el backend (ruta relativa a api/).
  String urlImagen(String ruta) => _http.rutaActual + ruta;

  /// Formulario público de inscripción de la sede (registro.php junto a api/).
  static Uri urlFormulario(String rutaApi, int sucursalId) =>
      Uri.parse(rutaApi).resolve('../registro.php?sede=$sucursalId&app=1');
}
