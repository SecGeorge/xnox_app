import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';

void main() {
  late HttpServer servidor;
  late Map<String, dynamic> recibido;
  late Map<String, dynamic> respuesta;
  Future<void> Function()? alRecibir;

  setUp(() async {
    alRecibir = null;
    servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servidor.listen((peticion) async {
      recibido = jsonDecode(await utf8.decoder.bind(peticion).join());
      await alRecibir?.call();
      peticion.response.headers.contentType = ContentType.json;
      peticion.response.write(jsonEncode(respuesta));
      await peticion.response.close();
    });
    HttpService().aplicarRuta('http://127.0.0.1:${servidor.port}/');
    SharedPreferences.setMockInitialValues({
      'idUsuario': '15',
      'idSucursal': '2',
      'tokenSesion': 'token-viejo',
    });
  });

  tearDown(() => servidor.close(force: true));

  test('se identifica con el token y guarda el renovado', () async {
    respuesta = {'resultado': true, 'tokenSesion': 'token-nuevo'};
    expect(await HttpService().intentarRecuperarSesion(), isTrue);
    expect(recibido['usuario_id'], '15');
    expect(recibido['token_sesion'], 'token-viejo');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('tokenSesion'), 'token-nuevo');
  });

  test('un servidor anterior no devuelve token: se conserva', () async {
    respuesta = {'resultado': true};
    expect(await HttpService().intentarRecuperarSesion(), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('tokenSesion'), 'token-viejo');
  });

  test('si el servidor la rechaza, no se recupera', () async {
    respuesta = {'resultado': false, 'error': 'Tu sesión venció.'};
    expect(await HttpService().intentarRecuperarSesion(), isFalse);
  });

  test('si se cerró sesión mientras tanto, no guarda el token', () async {
    respuesta = {'resultado': true, 'tokenSesion': 'token-nuevo'};
    final prefs = await SharedPreferences.getInstance();
    alRecibir = () async => prefs.clear();
    await HttpService().intentarRecuperarSesion();
    expect(prefs.getString('tokenSesion'), isNull);
  });
}
