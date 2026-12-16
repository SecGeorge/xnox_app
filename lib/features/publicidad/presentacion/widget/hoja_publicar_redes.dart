import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/imagen_red.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/publicidad/datos/repositorio_redes.dart';
import 'package:xnox_app/features/publicidad/dominio/entidades/publicidad.dart';
import 'package:video_player/video_player.dart';

/// Comparte un anuncio de Publicidad en las redes, ahora o programado, como
/// el botón «Compartir» de la Publicidad del web. Se publica la foto del
/// anuncio (solo Facebook e Instagram) o un video del celular (también
/// TikTok).
Future<void> mostrarPublicarEnRedes(BuildContext context, Publicidad pub) {
  return mostrarHojaModerna<void>(
    context,
    builder: (_) => _HojaPublicarRedes(pub: pub),
  );
}

extension on RedSocial {
  Color get color => switch (this) {
    RedSocial.facebook => const Color(0xFF1877F2),
    RedSocial.instagram => const Color(0xFFE1306C),
    RedSocial.tiktok => const Color(0xFF111827),
  };

  IconData get icono => switch (this) {
    RedSocial.facebook => Icons.facebook_rounded,
    RedSocial.instagram => Icons.camera_alt_rounded,
    RedSocial.tiktok => Icons.music_note_rounded,
  };
}

class _HojaPublicarRedes extends StatefulWidget {
  final Publicidad pub;

  const _HojaPublicarRedes({required this.pub});

  @override
  State<_HojaPublicarRedes> createState() => _HojaPublicarRedesState();
}

class _HojaPublicarRedesState extends State<_HojaPublicarRedes> {
  final _repo = RepositorioRedes();
  late final TextEditingController _texto;

  List<CuentaRed>? _cuentas;
  String? _errorCarga;
  final Set<RedSocial> _redes = {};
  bool _programar = false;
  late DateTime _cuando;
  String? _paso; // no null mientras publica
  double? _avance; // subida del video, 0..1

  /// Qué se publica: la foto del anuncio o un video del celular.
  late bool _esVideo;
  File? _video;
  int _videoBytes = 0;
  VideoPlayerController? _reproductor;
  bool _leyendoVideo = false;

  CreadorTiktok? _tiktok;
  String? _errorTiktok;
  String? _privacidad;

  bool get _tieneFoto => widget.pub.imagenUrl != null;
  Duration? get _duracion => _reproductor?.value.duration;

  @override
  void initState() {
    super.initState();
    final p = widget.pub;
    _texto = TextEditingController(
      text: [p.titulo.trim(), p.descripcion.trim()]
          .where((t) => t.isNotEmpty)
          .join('\n\n'),
    )..addListener(() => setState(() {}));
    _cuando = _proximaHora();
    _esVideo = !_tieneFoto;
    _cargar();
  }

  @override
  void dispose() {
    _texto.dispose();
    _reproductor?.dispose();
    super.dispose();
  }

  /// La próxima hora en punto con al menos 10 minutos de margen.
  static DateTime _proximaHora() {
    final m = DateTime.now().add(const Duration(minutes: 10));
    return DateTime(m.year, m.month, m.day, m.hour + 1);
  }

  Future<void> _cargar() async {
    setState(() {
      _cuentas = null;
      _errorCarga = null;
    });
    try {
      final cuentas = await _repo.cuentas();
      if (!mounted) return;
      setState(() {
        _cuentas = cuentas;
        _redes
          ..clear()
          ..addAll(cuentas.where((c) => _sePuede(c)).map((c) => c.red));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorCarga = e.toString().replaceFirst('Exception: ', ''));
    }
    _cargarTiktokSiHaceFalta();
  }

  /// Por qué no se puede usar esa red con lo elegido (null = se puede).
  String? _motivoNoRed(RedSocial red, CuentaRed? cuenta) {
    if (cuenta == null) return 'Sin conectar';
    if (red.soloVideo && !_esVideo) return 'Solo videos';
    if (red == RedSocial.tiktok && cuenta.vencida) return 'Conexión vencida';
    return null;
  }

  bool _sePuede(CuentaRed c) => _motivoNoRed(c.red, c) == null;

  /// Al pasar de video a foto se quita TikTok; al volver al video se ofrece.
  void _cambiarTipo(bool video) {
    if (video == _esVideo) return;
    setState(() {
      _esVideo = video;
      final cuentas = _cuentas ?? const [];
      if (!video) {
        _redes.removeWhere((r) => r.soloVideo);
      } else {
        for (final c in cuentas) {
          if (c.red.soloVideo && _sePuede(c)) _redes.add(c.red);
        }
      }
    });
    _cargarTiktokSiHaceFalta();
    if (video && _video == null) _elegirVideo();
  }

  Future<void> _cargarTiktokSiHaceFalta() async {
    if (!_redes.contains(RedSocial.tiktok) || _tiktok != null) return;
    setState(() => _errorTiktok = null);
    try {
      final t = await _repo.creadorTiktok();
      if (!mounted) return;
      setState(() {
        _tiktok = t;
        if (!t.privacidades.contains(_privacidad)) _privacidad = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorTiktok = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _elegirVideo() async {
    final XFile? elegido;
    try {
      elegido = await ImagePicker().pickVideo(source: ImageSource.gallery);
    } catch (_) {
      if (mounted) {
        mostrarMensaje(context, 'No se pudo abrir la galería', tipo: TipoMensaje.error);
      }
      return;
    }
    if (elegido == null || !mounted) return;
    final archivo = File(elegido.path);
    final ext = archivo.path.split('.').last.toLowerCase();
    if (!RepositorioRedes.extensionesVideo.contains(ext)) {
      mostrarMensaje(
        context,
        'Formato no permitido. Usa ${RepositorioRedes.extensionesVideo.join(', ')}',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    final bytes = await archivo.length();
    if (!mounted) return;
    if (bytes > RepositorioRedes.maxVideoBytes) {
      mostrarMensaje(
        context,
        'El video pesa ${_mb(bytes)}: el máximo es 250 MB. Compártelo más liviano (720p suele bastar).',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    setState(() => _leyendoVideo = true);
    final anterior = _reproductor;
    final nuevo = VideoPlayerController.file(archivo);
    try {
      await nuevo.initialize();
      await nuevo.setLooping(true);
      await nuevo.setVolume(0);
    } catch (_) {
      // Sin vista previa igual se puede publicar: el servidor lo revisa.
    }
    if (!mounted) {
      nuevo.dispose();
      return;
    }
    setState(() {
      _video = archivo;
      _videoBytes = bytes;
      _reproductor = nuevo.value.isInitialized ? nuevo : null;
      _leyendoVideo = false;
    });
    if (!nuevo.value.isInitialized) nuevo.dispose();
    anterior?.dispose();
  }

  static String _mb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB';

  static String _duracionTexto(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  void _elegirPrivacidad(String? v) => setState(() => _privacidad = v);

  int get _hashtags => '#'.allMatches(_texto.text).length;

  /// Por qué no se puede enviar todavía (null = se puede).
  String? get _motivoNoEnviar {
    if (_esVideo && _video == null) return 'Elige el video que vas a publicar';
    if (!_esVideo && !_tieneFoto) return 'Este anuncio no tiene foto: elige un video';
    if (_redes.isEmpty) return 'Elige al menos una red';
    final dur = _duracion;
    if (_esVideo && dur != null && dur.inSeconds > RepositorioRedes.maxVideoSegundos) {
      return 'El video dura más de 15 minutos';
    }
    if (_redes.contains(RedSocial.tiktok)) {
      if (_privacidad == null) return 'Elige quién puede ver el video en TikTok';
      final max = _tiktok?.maxSegundos;
      if (max != null && dur != null && dur.inSeconds > max) {
        return 'TikTok acepta videos de hasta ${_duracionTexto(Duration(seconds: max))} en esta cuenta';
      }
    }
    if (_texto.text.length > RepositorioRedes.maxTexto) {
      return 'El texto pasa de ${RepositorioRedes.maxTexto} caracteres';
    }
    if (_redes.contains(RedSocial.instagram) &&
        _hashtags > RepositorioRedes.maxHashtagsInstagram) {
      return 'Instagram acepta como máximo 30 hashtags';
    }
    if (_programar) {
      if (_cuando.isBefore(DateTime.now().add(const Duration(minutes: 1)))) {
        return 'Elige una hora que aún no haya pasado';
      }
      if (_cuando.isAfter(DateTime.now().add(const Duration(days: 90)))) {
        return 'Se puede programar hasta 90 días adelante';
      }
    }
    return null;
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _cuando,
      firstDate: DateTime(hoy.year, hoy.month, hoy.day),
      lastDate: hoy.add(const Duration(days: 89)),
    );
    if (d == null || !mounted) return;
    setState(() {
      _cuando = DateTime(d.year, d.month, d.day, _cuando.hour, _cuando.minute);
    });
  }

  Future<void> _elegirHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_cuando),
    );
    if (t == null || !mounted) return;
    setState(() {
      _cuando = DateTime(
        _cuando.year,
        _cuando.month,
        _cuando.day,
        t.hour,
        t.minute,
      );
    });
  }

  Future<void> _enviar() async {
    final motivo = _motivoNoEnviar;
    if (motivo != null) {
      mostrarMensaje(context, motivo, tipo: TipoMensaje.advertencia);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _paso = 'Preparando…');
    await _reproductor?.pause();
    void alPaso(String p) {
      if (mounted) setState(() => _paso = p);
    }

    try {
      if (_esVideo) {
        await _repo.publicarVideo(
          publicidadId: widget.pub.id,
          video: _video!,
          nombre: widget.pub.titulo,
          texto: _texto.text,
          redes: _redes,
          duracion: _duracion,
          privacidadTiktok: _privacidad,
          programadaPara: _programar ? _cuando : null,
          alPaso: (p) {
            alPaso(p);
            if (mounted && !p.startsWith('Subiendo')) setState(() => _avance = null);
          },
          alProgreso: (a) {
            if (mounted) setState(() => _avance = a);
          },
        );
      } else {
        await _repo.publicarAnuncio(
          publicidadId: widget.pub.id!,
          imagenUrl: widget.pub.imagenUrl!,
          nombre: widget.pub.titulo,
          texto: _texto.text,
          redes: _redes,
          programadaPara: _programar ? _cuando : null,
          alPaso: alPaso,
        );
      }
      if (!mounted) return;
      mostrarMensaje(
        context,
        _programar
            ? 'Programada para el ${DateFormat("d MMM, h:mm a", 'es').format(_cuando)}'
            : 'Publicando… en unos segundos aparece en tus redes',
        tipo: TipoMensaje.exito,
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _paso = null;
        _avance = null;
      });
      mostrarMensaje(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        tipo: TipoMensaje.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuentas = _cuentas;
    final hayCuentas = cuentas != null && cuentas.isNotEmpty;
    final enviando = _paso != null;
    return HojaModerna(
      icono: Icons.share_rounded,
      titulo: 'Publicar en redes',
      subtitulo: widget.pub.titulo,
      alturaMaxima: 0.94,
      pie: !hayCuentas
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (enviando) ...[
                  Text(
                    _avance == null
                        ? _paso!
                        : '$_paso ${(_avance! * 100).round()} %',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                  if (_avance != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: _avance,
                          minHeight: 6,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
                BotonHoja(
                  texto: _programar ? 'Programar' : 'Publicar ahora',
                  icono: _programar
                      ? Icons.schedule_send_rounded
                      : Icons.send_rounded,
                  cargando: enviando,
                  onPressed: _motivoNoEnviar == null ? _enviar : null,
                ),
              ],
            ),
      child: _contenido(cuentas, enviando),
    );
  }

  Widget _contenido(List<CuentaRed>? cuentas, bool enviando) {
    if (_errorCarga != null) {
      return _Vacio(
        icono: Icons.cloud_off_rounded,
        titulo: 'No se pudo consultar tus redes',
        texto: _errorCarga!,
        accion: TextButton.icon(
          onPressed: _cargar,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reintentar'),
        ),
      );
    }
    if (cuentas == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (cuentas.isEmpty) {
      return const _Vacio(
        icono: Icons.link_off_rounded,
        titulo: 'Aún no hay redes conectadas',
        texto:
            'Conecta Facebook o Instagram desde el panel web, en '
            'Marketing › Redes sociales › Cuentas. Después podrás '
            'compartir tus anuncios desde aquí.',
      );
    }
    final porRed = {for (final c in cuentas) c.red: c};
    final motivo = _motivoNoEnviar;
    return AbsorbPointer(
      absorbing: enviando,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Titulo('¿Qué publicas?'),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(
                value: false,
                enabled: _tieneFoto,
                icon: const Icon(Icons.image_rounded),
                label: const Text('Foto del anuncio'),
              ),
              const ButtonSegment(
                value: true,
                icon: Icon(Icons.videocam_rounded),
                label: Text('Video'),
              ),
            ],
            selected: {_esVideo},
            onSelectionChanged: (v) => _cambiarTipo(v.first),
          ),
          const SizedBox(height: 10),
          if (_esVideo) _vistaVideo() else _vistaFoto(),
          const SizedBox(height: 18),
          const _Titulo('¿Dónde lo publicas?'),
          const SizedBox(height: 8),
          for (final red in RedSocial.values) ...[
            _OpcionRed(
              red: red,
              cuenta: porRed[red],
              motivoNo: _motivoNoRed(red, porRed[red]),
              elegida: _redes.contains(red),
              onTap: _motivoNoRed(red, porRed[red]) != null
                  ? null
                  : () {
                      setState(() {
                        _redes.contains(red)
                            ? _redes.remove(red)
                            : _redes.add(red);
                      });
                      _cargarTiktokSiHaceFalta();
                    },
            ),
            const SizedBox(height: 8),
          ],
          if (_redes.contains(RedSocial.tiktok)) ..._opcionesTiktok(),
          const SizedBox(height: 10),
          const _Titulo('Texto de la publicación'),
          const SizedBox(height: 8),
          TextField(
            controller: _texto,
            minLines: 4,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Cuéntales de qué se trata… #gimnasio',
              helperText: _hashtags > 0
                  ? '$_hashtags hashtag${_hashtags == 1 ? '' : 's'}'
                  : 'Los #hashtags ayudan a que te encuentren',
              counterText:
                  '${_texto.text.length}/${RepositorioRedes.maxTexto}',
            ),
          ),
          const SizedBox(height: 14),
          const _Titulo('¿Cuándo?'),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.bolt_rounded),
                label: Text('Ahora'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.event_rounded),
                label: Text('Programar'),
              ),
            ],
            selected: {_programar},
            onSelectionChanged: (s) => setState(() => _programar = s.first),
          ),
          if (_programar) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _Selector(
                    icono: Icons.calendar_today_rounded,
                    texto: toBeginningOfSentenceCase(
                      DateFormat("EEE d 'de' MMM", 'es').format(_cuando),
                    ),
                    onTap: _elegirFecha,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Selector(
                    icono: Icons.access_time_rounded,
                    texto: DateFormat('h:mm a', 'es').format(_cuando),
                    onTap: _elegirHora,
                  ),
                ),
              ],
            ),
          ],
          if (motivo != null && !enviando) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColores.advertencia,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    motivo,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColores.advertencia,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

extension on _HojaPublicarRedesState {
  Widget _vistaFoto() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppEspaciado.radio),
          child: Container(
            height: 180,
            color: const Color(0xFF0B0F14),
            child: imagenRed(
              widget.pub.imagenUrl!,
              fit: BoxFit.contain,
              cacheWidth: 900,
              errorBuilder: (_, _, _) => const Center(
                child: Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 40,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Las fotos se publican en Facebook e Instagram (TikTok solo acepta '
          'videos). Si no entra en las medidas de Instagram se le agregan '
          'bordes blancos, sin recortarla.',
          style: TextStyle(fontSize: 11.5, color: AppColores.textoSecundario),
        ),
      ],
    );
  }

  Widget _vistaVideo() {
    if (_leyendoVideo) {
      return Container(
        height: 180,
        decoration: BoxDecoration(
          color: const Color(0xFF0B0F14),
          borderRadius: BorderRadius.circular(AppEspaciado.radio),
        ),
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }
    final video = _video;
    if (video == null) {
      return Material(
        color: AppColores.fondo,
        borderRadius: BorderRadius.circular(AppEspaciado.radio),
        child: InkWell(
          onTap: _elegirVideo,
          borderRadius: BorderRadius.circular(AppEspaciado.radio),
          child: Container(
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppEspaciado.radio),
              border: Border.all(color: AppColores.borde, width: 1.4),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.video_library_rounded, size: 40, color: AppColores.primario),
                const SizedBox(height: 8),
                Text(
                  'Elegir video de la galería',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'MP4 o MOV · hasta 250 MB y 15 minutos',
                  style: TextStyle(fontSize: 12, color: AppColores.textoSecundario),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final rep = _reproductor;
    final dur = _duracion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppEspaciado.radio),
          child: Container(
            height: 200,
            color: const Color(0xFF0B0F14),
            child: rep == null
                ? const Center(
                    child: Icon(Icons.movie_rounded, color: Colors.white54, size: 44),
                  )
                : GestureDetector(
                    onTap: () => rep.value.isPlaying ? rep.pause() : rep.play(),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: AspectRatio(
                            aspectRatio: rep.value.aspectRatio,
                            child: VideoPlayer(rep),
                          ),
                        ),
                        ValueListenableBuilder<VideoPlayerValue>(
                          valueListenable: rep,
                          builder: (_, v, _) => v.isPlaying
                              ? const SizedBox.shrink()
                              : Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.45),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 32,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.movie_outlined, size: 16, color: AppColores.textoSecundario),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                [
                  if (dur != null && dur > Duration.zero) _HojaPublicarRedesState._duracionTexto(dur),
                  _HojaPublicarRedesState._mb(_videoBytes),
                ].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario),
              ),
            ),
            TextButton.icon(
              onPressed: _elegirVideo,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('Cambiar'),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _opcionesTiktok() {
    final t = _tiktok;
    if (_errorTiktok != null) {
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const Icon(Icons.error_outline_rounded, size: 18, color: AppColores.error),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'TikTok: $_errorTiktok',
                  style: const TextStyle(fontSize: 12.5, color: AppColores.error),
                ),
              ),
              TextButton(
                onPressed: _cargarTiktokSiHaceFalta,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      ];
    }
    if (t == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(minHeight: 2),
        ),
      ];
    }
    return [
      const SizedBox(height: 4),
      DropdownButtonFormField<String>(
        initialValue: _privacidad,
        decoration: const InputDecoration(
          labelText: '¿Quién puede ver el video en TikTok?',
        ),
        items: [
          for (final p in t.privacidades)
            DropdownMenuItem(value: p, child: Text(CreadorTiktok.textoPrivacidad(p))),
        ],
        onChanged: _elegirPrivacidad,
      ),
      const SizedBox(height: 8),
    ];
  }
}

class _Titulo extends StatelessWidget {
  final String texto;

  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Text(
    texto,
    style: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: AppColores.textoPrincipal,
    ),
  );
}

class _OpcionRed extends StatelessWidget {
  final RedSocial red;
  final CuentaRed? cuenta;
  final String? motivoNo;
  final bool elegida;
  final VoidCallback? onTap;

  const _OpcionRed({
    required this.red,
    required this.cuenta,
    required this.motivoNo,
    required this.elegida,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final conectada = cuenta != null;
    final disponible = motivoNo == null;
    final c = red.color;
    final detalle = !conectada
        ? 'Sin conectar'
        : [
            cuenta!.etiqueta,
            if (motivoNo != null) motivoNo!
            else if (cuenta!.vencida) 'conexión vencida',
          ].join(' · ');
    return Opacity(
      opacity: disponible ? 1 : 0.5,
      child: Material(
        color: elegida ? c.withValues(alpha: 0.08) : AppColores.fondo,
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
              border: Border.all(
                color: elegida ? c : AppColores.borde,
                width: elegida ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  child: Icon(red.icono, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        red.nombre,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        detalle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: conectada && cuenta!.vencida
                              ? AppColores.advertencia
                              : AppColores.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ),
                if (disponible)
                  Icon(
                    elegida
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: elegida ? c : AppColores.textoSecundario,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Selector extends StatelessWidget {
  final IconData icono;
  final String? texto;
  final VoidCallback onTap;

  const _Selector({required this.icono, required this.texto, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColores.fondo,
      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
            border: Border.all(color: AppColores.borde),
          ),
          child: Row(
            children: [
              Icon(icono, size: 18, color: AppColores.primario),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  texto ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  final IconData icono;
  final String titulo;
  final String texto;
  final Widget? accion;

  const _Vacio({
    required this.icono,
    required this.titulo,
    required this.texto,
    this.accion,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Icon(icono, size: 46, color: AppColores.textoSecundario),
          const SizedBox(height: 10),
          Text(
            titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: const TextStyle(
              height: 1.4,
              color: AppColores.textoSecundario,
            ),
          ),
          ?accion,
        ],
      ),
    );
  }
}
