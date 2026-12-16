import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';

/// Red donde se puede publicar desde la app. TikTok solo acepta videos: con
/// una foto se publica solo en Facebook e Instagram.
enum RedSocial {
  facebook('Facebook'),
  instagram('Instagram'),
  tiktok('TikTok', soloVideo: true);

  final String nombre;
  final bool soloVideo;
  const RedSocial(this.nombre, {this.soloVideo = false});
}

/// Cuenta conectada en el panel web (Marketing › Redes sociales).
class CuentaRed {
  final RedSocial red;
  final String nombre;
  final String usuario;
  final bool vencida;

  const CuentaRed({
    required this.red,
    required this.nombre,
    required this.usuario,
    required this.vencida,
  });

  String get etiqueta => usuario.isNotEmpty ? '@$usuario' : nombre;
}

/// Lo que TikTok deja elegir a esa cuenta (`redes_tiktok_creador`).
class CreadorTiktok {
  final List<String> privacidades;
  final int maxSegundos;

  const CreadorTiktok({required this.privacidades, required this.maxSegundos});

  /// Textos de redesMedia.js (PRIVACIDADES).
  static String textoPrivacidad(String v) => switch (v) {
    'PUBLIC_TO_EVERYONE' => 'Todos',
    'MUTUAL_FOLLOW_FRIENDS' => 'Amigos (se siguen mutuamente)',
    'FOLLOWER_OF_CREATOR' => 'Seguidores',
    'SELF_ONLY' => 'Solo yo (privado)',
    _ => v,
  };
}

/// Publica un anuncio de Publicidad en las redes con los mismos pasos que el
/// web (RedesPlanificador.precargarPublicidad + RedesComponer): la foto o el
/// video entra a la biblioteca de redes y se publica o programa desde ahí.
/// Usa `redes.php` tal cual; no hay nada propio de la app en el backend.
class RepositorioRedes {
  final HttpService _http;

  RepositorioRedes([HttpService? http]) : _http = http ?? HttpService();

  static const _ruta = 'redes.php';
  static const maxTexto = 2200; // RedesDominio::MAX_TEXTO
  static const maxHashtagsInstagram = 30;

  /// Topes de RedesDominio (MAX_VIDEO_BYTES, MAX_VIDEO_SEGUNDOS) y formatos
  /// que acepta guardarVideoSubido.
  static const maxVideoBytes = 250 * 1024 * 1024;
  static const maxVideoSegundos = 900;
  static const extensionesVideo = ['mp4', 'webm', 'mov', 'm4v'];

  Future<Map<String, dynamic>> _base() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'sucursal_id': int.tryParse(prefs.getString('idSucursal') ?? ''),
      'usuario_id': int.tryParse(prefs.getString('idUsuario') ?? ''),
    };
  }

  dynamic _datos(dynamic r) {
    if (r is Map && r['resultado'] == true) return r['datos'];
    if (r is Map && r['sin_conexion'] == true) {
      throw Exception('Sin conexión a internet');
    }
    final error = r is Map ? r['error']?.toString() : null;
    throw Exception(
      error == null || error.isEmpty
          ? 'No se pudo completar. Inténtalo otra vez.'
          : error,
    );
  }

  /// Igual que `llamar()` de redesApi.js: devuelve `datos` o lanza el error
  /// del servidor.
  Future<dynamic> _llamar(
    String metodo, [
    Map<String, dynamic> datos = const {},
    Duration espera = const Duration(seconds: 90),
  ]) async {
    final r = await _http.registrar(
      {'metodo': metodo, ...await _base(), ...datos},
      _ruta,
      espera: espera,
    );
    return _datos(r);
  }

  /// Cuentas conectadas en esta sucursal.
  Future<List<CuentaRed>> cuentas() async {
    final d = await _llamar('redes_estado', const {}, const Duration(seconds: 30));
    final cuentas = d is Map ? d['cuentas'] : null;
    if (cuentas is! Map) return const [];
    return [
      for (final red in RedSocial.values)
        if (cuentas[red.name] is Map)
          CuentaRed(
            red: red,
            nombre: cuentas[red.name]['nombre']?.toString() ?? red.nombre,
            usuario: cuentas[red.name]['usuario']?.toString() ?? '',
            vencida: cuentas[red.name]['vencida'] == true,
          ),
    ];
  }

  Future<CreadorTiktok> creadorTiktok() async {
    final d = await _llamar('redes_tiktok_creador', const {}, const Duration(seconds: 30));
    final privacidades = d is Map && d['privacidades'] is List
        ? [for (final p in d['privacidades'] as List) p.toString()]
        : const ['SELF_ONLY'];
    return CreadorTiktok(
      privacidades: privacidades,
      maxSegundos: d is Map ? int.tryParse('${d['max_segundos']}') ?? 600 : 600,
    );
  }

  /// Baja la foto del anuncio, la deja como Instagram la acepta, la sube a la
  /// biblioteca y publica. Con [programadaPara] queda en cola para esa hora.
  Future<String> publicarAnuncio({
    required int publicidadId,
    required String imagenUrl,
    required String nombre,
    required String texto,
    required Set<RedSocial> redes,
    DateTime? programadaPara,
    void Function(String paso)? alPaso,
  }) async {
    if (redes.any((r) => r.soloVideo)) {
      throw Exception('TikTok solo acepta videos');
    }
    alPaso?.call('Descargando la imagen…');
    final Uint8List original;
    try {
      final resp = await Dio().get<List<int>>(
        imagenUrl,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 40),
        ),
      );
      original = Uint8List.fromList(resp.data ?? const []);
    } catch (_) {
      throw Exception('No se pudo descargar la imagen del anuncio');
    }

    alPaso?.call('Preparando la foto…');
    final foto = await Isolate.run(() => prepararImagen(original));
    if (foto == null) throw Exception('No se pudo leer la imagen del anuncio');

    alPaso?.call('Subiendo la foto…');
    final subida = await _llamar('redes_biblioteca_subir', {
      'nombre': nombre.isEmpty ? 'Anuncio' : nombre,
      'imagen': 'data:image/jpeg;base64,${base64Encode(foto.jpeg)}',
      'ajustada': foto.ajustada ? 1 : 0,
    }, const Duration(minutes: 3));

    return _publicar(
      contenidoId: _idContenido(subida),
      publicidadId: publicidadId,
      texto: texto,
      redes: redes,
      programadaPara: programadaPara,
      alPaso: alPaso,
    );
  }

  /// Sube un video del celular a la biblioteca (multipart, como
  /// `llamarConArchivo` del web) y lo publica.
  Future<String> publicarVideo({
    required int? publicidadId,
    required File video,
    required String nombre,
    required String texto,
    required Set<RedSocial> redes,
    Duration? duracion,
    String? privacidadTiktok,
    DateTime? programadaPara,
    void Function(String paso)? alPaso,
    void Function(double avance)? alProgreso,
  }) async {
    if (redes.contains(RedSocial.tiktok) && (privacidadTiktok ?? '').isEmpty) {
      throw Exception('Elige quién puede ver el video en TikTok');
    }
    alPaso?.call('Subiendo el video…');
    final nombreArchivo = video.path.split('/').last;
    final form = FormData.fromMap({
      'payload': jsonEncode({
        'metodo': 'redes_biblioteca_subir',
        ...await _base(),
        'nombre': nombre.isEmpty ? nombreArchivo : nombre,
        'duracion': duracion == null ? null : duracion.inMilliseconds / 1000,
      }),
      'video': await MultipartFile.fromFile(video.path, filename: nombreArchivo),
    });
    final subida = _datos(
      await _http.subirConProgreso(form, _ruta, alProgreso: alProgreso),
    );

    return _publicar(
      contenidoId: _idContenido(subida),
      publicidadId: publicidadId,
      texto: texto,
      redes: redes,
      privacidadTiktok: privacidadTiktok,
      programadaPara: programadaPara,
      alPaso: alPaso,
    );
  }

  int _idContenido(dynamic subida) {
    final id = subida is Map ? int.tryParse('${subida['id']}') : null;
    if (id == null) throw Exception('No se guardó el archivo en la biblioteca');
    return id;
  }

  Future<String> _publicar({
    required int contenidoId,
    required int? publicidadId,
    required String texto,
    required Set<RedSocial> redes,
    String? privacidadTiktok,
    DateTime? programadaPara,
    void Function(String paso)? alPaso,
  }) async {
    alPaso?.call(programadaPara == null ? 'Publicando…' : 'Programando…');
    final r = await _llamar('redes_publicar', {
      'contenido_id': contenidoId,
      'texto': texto.trim(),
      'redes': [for (final red in redes) red.name],
      'enlace_id': null,
      'publicidad_id': publicidadId,
      'privacidad_tiktok': redes.contains(RedSocial.tiktok)
          ? privacidadTiktok
          : null,
      'programada_para': programadaPara == null
          ? null
          : '${_fecha(programadaPara)}:00',
      'app_titulo': null,
      'app_dias': null,
    }, const Duration(minutes: 2));
    return r is Map ? (r['mensaje']?.toString() ?? '') : '';
  }

  static String _dos(int n) => n.toString().padLeft(2, '0');

  static String _fecha(DateTime d) =>
      '${d.year}-${_dos(d.month)}-${_dos(d.day)} ${_dos(d.hour)}:${_dos(d.minute)}';
}

/// Foto lista para las redes.
class FotoRed {
  final Uint8List jpeg;

  /// Se le agregaron bordes blancos para entrar en las proporciones de
  /// Instagram.
  final bool ajustada;

  const FotoRed(this.jpeg, this.ajustada);
}

/// Como `prepararImagen` de redesMedia.js: Instagram acepta JPEG entre 4:5 y
/// 1.91:1. Se achica a 1440 px y, si se sale del rango, se le agregan bordes
/// blancos en vez de recortarla. Corre en un isolate: en un celular modesto
/// tarda.
FotoRed? prepararImagen(Uint8List bytes) {
  img.Image? fuente;
  try {
    fuente = img.decodeImage(bytes);
  } catch (_) {
    fuente = null; // archivo cortado o dañado
  }
  if (fuente == null) return null;
  const maxLado = 1440;
  var foto = img.bakeOrientation(fuente);
  final lado = foto.width > foto.height ? foto.width : foto.height;
  if (lado > maxLado) {
    foto = foto.width >= foto.height
        ? img.copyResize(foto, width: maxLado, interpolation: img.Interpolation.average)
        : img.copyResize(foto, height: maxLado, interpolation: img.Interpolation.average);
  }
  final w = foto.width;
  final h = foto.height;
  var cw = w;
  var ch = h;
  if (w / h < 0.8) cw = (h * 0.8).round();
  if (w / h > 1.91) ch = (w / 1.91).round();
  final ajustada = cw != w || ch != h;
  if (ajustada) {
    final lienzo = img.Image(width: cw, height: ch, numChannels: 3);
    img.fill(lienzo, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(
      lienzo,
      foto,
      dstX: ((cw - w) / 2).round(),
      dstY: ((ch - h) / 2).round(),
    );
    foto = lienzo;
  } else if (foto.numChannels == 4) {
    // JPEG no tiene transparencia: lo transparente queda blanco, como el
    // canvas del web.
    final lienzo = img.Image(width: w, height: h, numChannels: 3);
    img.fill(lienzo, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(lienzo, foto);
    foto = lienzo;
  }
  return FotoRed(img.encodeJpg(foto, quality: 90), ajustada);
}
