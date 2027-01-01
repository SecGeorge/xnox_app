import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/ajustes/dominio/entidades/datos_negocio.dart';
import 'package:xnox_app/features/ajustes/dominio/entidades/perfil_usuario.dart';

/// Acceso a los datos de la sección "Ajustes": perfil del usuario,
/// datos del negocio y cambio de contraseña.
class RepositorioAjustesImpl {
  final HttpService _httpService;

  RepositorioAjustesImpl(this._httpService);

  Future<int> _usuarioId() async {
    final prefs = await SharedPreferences.getInstance();
    return int.tryParse(prefs.getString('idUsuario') ?? '') ?? 0;
  }

  /// Construye la URL absoluta del logo a partir de la ruta relativa que
  /// guarda el backend (ej. "imagenes/logo/x.png").
  String? _urlLogo(dynamic ruta) {
    final r = ruta?.toString().trim() ?? '';
    if (r.isEmpty) return null;
    if (r.startsWith('http')) return r;
    final limpia = r.replaceFirst(RegExp(r'^(\.{1,2}/)+'), '');
    // Ruta de la empresa activa, no la constante: cada empresa tiene su
    // servidor y con la constante el logo se pedía siempre al de desarrollo.
    return '${HttpService().rutaActual}$limpia';
  }

  // ----------------------------------------------------------------- Perfil
  Future<PerfilUsuario?> obtenerPerfil() async {
    final resp = await _httpService.obtenerConDatos({
      'metodo': 'informacion_perfil',
      'idUsuario': await _usuarioId(),
    }, 'usuarios.php');
    if (resp is Map) {
      return PerfilUsuario.fromJson(Map<String, dynamic>.from(resp));
    }
    return null;
  }

  // -------------------------------------------------------- Datos del negocio
  Future<DatosNegocio> obtenerDatosNegocio() async {
    final resp = await _httpService.obtenerConDatos({
      'metodo': 'obtener',
    }, 'ajustes.php');

    if (resp is! Map) return DatosNegocio.vacio();
    final json = Map<String, dynamic>.from(resp);

    return DatosNegocio(
      id: int.tryParse(json['id']?.toString() ?? ''),
      nombre: json['nombre']?.toString() ?? '',
      telefono: json['telefono']?.toString() ?? '',
      direccion: json['direccion']?.toString() ?? '',
      logo: json['logo']?.toString() ?? '',
      logoUrl: _urlLogo(json['logo']),
      logoAppUrl: _urlLogo(json['logo_app']),
      yapeNumero: json['yape_numero']?.toString() ?? '',
      yapeTitular: json['yape_titular']?.toString() ?? '',
      yapeQr: json['yape_qr']?.toString() ?? '',
      yapeQrUrl: _urlLogo(json['yape_qr']),
      paletaApp: (json['paleta_app']?.toString().trim() ?? '').isEmpty
          ? null
          : json['paleta_app'].toString().trim(),
    );
  }

  /// Guarda en el servidor la plantilla de colores de la app, para que la vean
  /// todos los dispositivos del gimnasio. Devuelve `null` si todo salió bien o
  /// un mensaje de error legible.
  Future<String?> guardarPaleta(String paleta) async {
    final resp = await _httpService.registrar({
      'metodo': 'guardar_paleta',
      'paleta': paleta,
    }, 'ajustes.php');

    if (resp is Map && resp['error'] != null) {
      return resp['error'].toString();
    }

    final fila = resp is List && resp.isNotEmpty ? resp.first : resp;
    // Un servidor que aún no tiene `guardar_paleta` no responde nada.
    if (fila is! Map || fila['voit_exito']?.toString() != '1') {
      return (fila is Map ? fila['voit_message']?.toString() : null) ??
          'El servidor del gimnasio aún no permite guardar los colores';
    }
    return null;
  }

  /// Sube el logo propio de la app ([logoBase64] con encabezado data:), o lo
  /// quita si es `null` para volver al logo normal del gimnasio. Devuelve
  /// `null` si salió bien o un mensaje de error legible.
  Future<String?> guardarLogoApp(String? logoBase64) async {
    final resp = await _httpService.registrar({
      'metodo': 'guardar_logo_app',
      'logo': logoBase64 ?? '',
    }, 'ajustes.php');

    if (resp is Map && resp['error'] != null) {
      return resp['error'].toString();
    }

    final fila = resp is List && resp.isNotEmpty ? resp.first : resp;
    // Un servidor que aún no tiene `guardar_logo_app` no responde nada.
    if (fila is! Map || fila['voit_exito']?.toString() != '1') {
      return (fila is Map ? fila['voit_message']?.toString() : null) ??
          'El servidor del gimnasio aún no permite cambiar el logo de la app';
    }
    return null;
  }

  /// Guarda la configuración de pago por Yape del negocio. [qrBase64] es la
  /// imagen del QR en base64 (con encabezado data:) o `null` si no cambió.
  /// Devuelve `null` si todo salió bien o un mensaje de error legible.
  Future<String?> guardarYape({
    required int id,
    required String numero,
    required String titular,
    String? qrBase64,
  }) async {
    final resp = await _httpService.registrar({
      'metodo': 'guardar_yape',
      'yape': {
        'id': id,
        'yape_numero': numero,
        'yape_titular': titular,
        'yape_qr': qrBase64 ?? '',
        'yapeQrCambia': qrBase64 != null,
      },
    }, 'ajustes.php');

    if (resp is Map && resp['error'] != null) {
      return resp['error'].toString();
    }

    final fila = resp is List && resp.isNotEmpty ? resp.first : resp;
    if (fila is Map) {
      final exito = fila['voit_exito']?.toString() == '1';
      if (!exito) {
        return fila['voit_message']?.toString() ??
            'No se pudo guardar la configuración de Yape';
      }
    }
    return null;
  }

  /// Guarda los datos del negocio. Devuelve `null` si todo salió bien o un
  /// mensaje de error legible para mostrar al usuario.
  Future<String?> guardarDatosNegocio(DatosNegocio datos) async {
    final resp = await _httpService.registrar({
      'metodo': 'registrar',
      'ajustes': {
        'id': datos.id,
        // Mantenemos el logo actual: no se edita desde la app.
        'logo': datos.logo,
        'logoCambia': false,
        'nombre': datos.nombre,
        'direccion': datos.direccion,
        'telefono': datos.telefono,
      },
    }, 'ajustes.php');

    // Error lanzado por el dominio/controlador del backend.
    if (resp is Map && resp['error'] != null) {
      return resp['error'].toString();
    }

    // El SP responde con voit_exito ('1' = éxito) y voit_message.
    final fila = resp is List && resp.isNotEmpty ? resp.first : resp;
    if (fila is Map) {
      final exito = fila['voit_exito']?.toString() == '1';
      if (!exito) {
        return fila['voit_message']?.toString() ??
            'No se pudieron guardar los datos del negocio';
      }
    }
    return null;
  }

  // --------------------------------------------------------------- Seguridad
  /// Verifica que [actual] coincida con la contraseña vigente del usuario.
  Future<bool> verificarPassword(String actual) async {
    final resp = await _httpService.obtenerConDatos({
      'metodo': 'verifica_pass',
      'password': actual,
      'id': await _usuarioId(),
    }, 'usuarios.php');
    return resp == true;
  }

  /// Cambia la contraseña del usuario. Devuelve `null` si salió bien o un
  /// mensaje de error legible. El servidor exige [actual]: es la prueba de que
  /// quien la cambia es el dueño de la cuenta.
  Future<String?> cambiarPassword(String actual, String nueva) async {
    final prefs = await SharedPreferences.getInstance();
    final resp = await _httpService.obtenerConDatos({
      'metodo': 'cambiar_pass',
      'password': nueva,
      'password_actual': actual,
      'idUsuario': await _usuarioId(),
      'token_sesion': prefs.getString('tokenSesion') ?? '',
    }, 'usuarios.php');

    if (resp == true) return null;
    if (resp is Map && resp['error'] != null) return resp['error'].toString();
    return 'No se pudo cambiar la contraseña';
  }
}
