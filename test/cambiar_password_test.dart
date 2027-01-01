import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/ajustes/datos/repositorios/repositorio_ajustes_impl.dart';

class _HttpFalso implements HttpService {
  _HttpFalso(this.respuesta);

  final dynamic respuesta;
  Map<String, dynamic>? enviado;

  @override
  Future<dynamic> obtenerConDatos(
    Map<String, dynamic> datos,
    String ruta,
  ) async {
    enviado = datos;
    return respuesta;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'idUsuario': '15',
      'tokenSesion': 'token-firmado',
    }),
  );

  test('manda la contraseña actual y el token de la sesión', () async {
    final http = _HttpFalso(true);
    final error = await RepositorioAjustesImpl(
      http,
    ).cambiarPassword('actual1', 'nueva1');
    expect(error, isNull);
    expect(http.enviado?['metodo'], 'cambiar_pass');
    expect(http.enviado?['password_actual'], 'actual1');
    expect(http.enviado?['password'], 'nueva1');
    expect(http.enviado?['token_sesion'], 'token-firmado');
  });

  test('muestra el motivo que da el servidor', () async {
    final http = _HttpFalso({'error': 'La contraseña actual es incorrecta'});
    expect(
      await RepositorioAjustesImpl(http).cambiarPassword('mala', 'nueva1'),
      'La contraseña actual es incorrecta',
    );
  });
}
