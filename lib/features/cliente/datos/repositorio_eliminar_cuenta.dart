import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/database/base_datos_local.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/cliente/datos/almacen_rutinas.dart';

/// Eliminación de la cuenta del socio desde la app (Apple 5.1.1 v).
///
/// Usa `usuarios.php → eliminar_cuenta`: borra su acceso a la app y conserva su
/// ficha de cliente en el gimnasio. El método tiene que estar desplegado en
/// TODOS los gimnasios antes de publicar una versión con esto en true; donde
/// falte, la app solo mostrará que no se pudo eliminar.
const bool eliminarCuentaDisponible = true;

class RepositorioEliminarCuenta {
  RepositorioEliminarCuenta([HttpService? http]) : _http = http ?? HttpService();

  final HttpService _http;

  /// Pide al gimnasio que elimine la cuenta. Devuelve el mensaje de error, o
  /// null si se eliminó. El backend debe comprobar [password] y el token de la
  /// sesión, y responder `{"voit_exito": 1}` solo si borró el acceso.
  Future<String?> eliminar(String password) async {
    const fallo = 'No se pudo eliminar tu cuenta. Inténtalo de nuevo.';
    // El gimnasio conserva el entrenamiento: se sube lo pendiente antes de
    // perder la sesión y borrar la copia del teléfono.
    try {
      await AlmacenRutinas.instancia.sincronizarEntrenamiento().timeout(
        const Duration(seconds: 8),
      );
    } catch (_) {}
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
