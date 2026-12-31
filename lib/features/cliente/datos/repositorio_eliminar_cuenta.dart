import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/database/base_datos_local.dart';
import 'package:xnox_app/core/network/http_service.dart';

/// Eliminación de la cuenta del socio desde la app (Apple 5.1.1 v).
///
/// Depende de `usuarios.php → eliminar_cuenta`, que TODAVÍA NO EXISTE en el
/// backend. Mientras esto esté en false la opción no se muestra; hay que
/// ponerlo en true cuando el método esté desplegado en todos los gimnasios, y
/// antes de enviar la app a revisión de la App Store.
const bool eliminarCuentaDisponible = false;

class RepositorioEliminarCuenta {
  RepositorioEliminarCuenta([HttpService? http]) : _http = http ?? HttpService();

  final HttpService _http;

  /// Pide al gimnasio que elimine la cuenta. Devuelve el mensaje de error, o
  /// null si se eliminó. El backend debe comprobar [password] y el token de la
  /// sesión, y responder `{"voit_exito": 1}` solo si borró los datos.
  Future<String?> eliminar(String password) async {
    const fallo = 'No se pudo eliminar tu cuenta. Inténtalo de nuevo.';
    final prefs = await SharedPreferences.getInstance();
    final r = await _http.registrar({
      'metodo': 'eliminar_cuenta',
      'idUsuario': prefs.getString('idUsuario') ?? '',
      'password': password,
      'token_sesion': prefs.getString('tokenSesion') ?? '',
    }, 'usuarios.php');
    if (r is! Map) return fallo;
    if (r['voit_exito']?.toString() != '1') {
      return (r['voit_mensaje'] ?? r['error'] ?? fallo).toString();
    }
    // La cuenta ya no existe: un fallo local no debe presentarse como error.
    try {
      await BaseDatosLocal.instancia.borrarDatosDelSocio();
    } catch (_) {}
    return null;
  }
}
