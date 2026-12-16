import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/caja/datos/repositorio_caja.dart';

String _soles(double v) => 'S/ ${NumberFormat('#,##0.00', 'es').format(v)}';

/// Aviso de caja cerrada. Si el rol puede abrir caja, ofrece abrirla ahí
/// mismo. Devuelve `true` cuando al cerrar el aviso ya hay una caja abierta,
/// para que quien lo llamó siga con el cobro.
///
/// [accion] completa la frase «Para … necesitas una caja abierta», p. ej.
/// «registrar el pago».
Future<bool> avisarCajaCerrada(
  BuildContext context, {
  required String accion,
}) async {
  final permisos = await Permisos.cargar();
  if (!context.mounted) return false;
  final puedeAbrir = permisos.tieneAlguno(PermisosMovil.cajaAperturaLegado);
  final abrir = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (_) => _DialogoCajaCerrada(accion: accion, puedeAbrir: puedeAbrir),
  );
  if (abrir != true || !context.mounted) return false;
  return mostrarAbrirCaja(context);
}

/// Hoja para abrir un turno de caja, como la pantalla Caja del web.
/// Devuelve `true` si la caja quedó abierta.
Future<bool> mostrarAbrirCaja(BuildContext context) async {
  final r = await mostrarHojaModerna<bool>(
    context,
    builder: (_) => const _HojaAbrirCaja(),
  );
  return r == true;
}

// ------------------------------------------------------------------ Aviso

class _DialogoCajaCerrada extends StatelessWidget {
  final String accion;
  final bool puedeAbrir;

  const _DialogoCajaCerrada({required this.accion, required this.puedeAbrir});

  @override
  Widget build(BuildContext context) {
    const alturaFoto = 120.0;
    const icono = 68.0;
    const ambar = AppColores.advertencia;

    return Dialog(
      backgroundColor: AppColores.superficie,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: alturaFoto + icono / 2,
            child: Stack(
              children: [
                Positioned.fill(
                  bottom: icono / 2,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        'assets/imagenes/inicio/tienda.jpg',
                        fit: BoxFit.cover,
                        cacheWidth: 900,
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.15),
                              Color.lerp(
                                AppColores.primario,
                                Colors.black,
                                0.4,
                              )!.withValues(alpha: 0.88),
                            ],
                          ),
                        ),
                      ),
                      const Positioned(
                        top: 14,
                        left: 16,
                        child: _Etiqueta(),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    width: icono,
                    height: icono,
                    decoration: BoxDecoration(
                      color: ambar,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColores.superficie,
                        width: 4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: ambar.withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.point_of_sale_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
            child: Column(
              children: [
                Text(
                  'La caja está cerrada',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Para $accion necesitas un turno de caja abierto en esta '
                  'sucursal. Así el dinero queda registrado en el cierre.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: AppColores.textoSecundario,
                  ),
                ),
                if (!puedeAbrir) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: ambar.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 18,
                          color: ambar,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tu rol no puede abrir caja. Pide a un encargado '
                            'que la abra y vuelve a intentarlo.',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: AppColores.textoPrincipal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (puedeAbrir) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: const Icon(Icons.lock_open_rounded, size: 20),
                      label: const Text(
                        'Abrir caja ahora',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppEspaciado.radio,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColores.textoPrincipal,
                      backgroundColor: AppColores.fondo,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppEspaciado.radio),
                      ),
                    ),
                    child: Text(
                      puedeAbrir ? 'Ahora no' : 'Entendido',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: AppColores.advertencia),
          SizedBox(width: 6),
          Text(
            'Sin turno abierto',
            style: TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- Abrir caja

class _HojaAbrirCaja extends StatefulWidget {
  const _HojaAbrirCaja();

  @override
  State<_HojaAbrirCaja> createState() => _HojaAbrirCajaState();
}

class _HojaAbrirCajaState extends State<_HojaAbrirCaja> {
  final _repo = RepositorioCaja();
  final _monto = TextEditingController();
  final _observacion = TextEditingController();

  List<CajaFisica>? _cajas;
  String? _errorCarga;
  CajaFisica? _elegida;
  InfoApertura? _info;
  bool _cargandoInfo = false;
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _cargarCajas();
  }

  @override
  void dispose() {
    _monto.dispose();
    _observacion.dispose();
    super.dispose();
  }

  Future<void> _cargarCajas() async {
    setState(() {
      _cajas = null;
      _errorCarga = null;
    });
    try {
      final cajas = await _repo.cajas();
      if (!mounted) return;
      setState(() => _cajas = cajas);
      if (cajas.length == 1) _elegir(cajas.first);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorCarga = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _elegir(CajaFisica caja) async {
    if (_elegida?.id == caja.id && _info != null) return;
    setState(() {
      _elegida = caja;
      _info = null;
      _cargandoInfo = true;
    });
    try {
      final info = await _repo.infoApertura(caja.id);
      if (!mounted || _elegida?.id != caja.id) return;
      _monto.text = info.montoPrecargado.toStringAsFixed(2);
      setState(() => _info = info);
    } catch (_) {
      // Sin la info del turno anterior igual se puede abrir, desde cero.
      if (!mounted || _elegida?.id != caja.id) return;
      _monto.text = '0.00';
      setState(() => _info = const InfoApertura());
    } finally {
      if (mounted && _elegida?.id == caja.id) {
        setState(() => _cargandoInfo = false);
      }
    }
  }

  bool get _yaAbierta => _info?.sesionAbiertaId != null;

  Future<void> _abrir() async {
    final caja = _elegida;
    if (caja == null) {
      mostrarMensaje(context, 'Elige una caja', tipo: TipoMensaje.advertencia);
      return;
    }
    if (_yaAbierta) {
      RepositorioCaja.aperturas.value++;
      Navigator.pop(context, true);
      return;
    }
    final monto = double.tryParse(_monto.text.trim().replaceAll(',', '.'));
    if (monto == null || monto < 0) {
      mostrarMensaje(
        context,
        'Escribe un monto inicial válido',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _abriendo = true);
    try {
      await _repo.abrir(
        cajaId: caja.id,
        montoInicial: monto,
        observacion: _observacion.text,
      );
      if (!mounted) return;
      mostrarMensaje(
        context,
        '${caja.nombre} abierta con ${_soles(monto)}',
        tipo: TipoMensaje.exito,
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _abriendo = false);
      mostrarMensaje(
        context,
        e.toString().replaceFirst('Exception: ', ''),
        tipo: TipoMensaje.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cajas = _cajas;
    final listo = _elegida != null && _info != null && !_cargandoInfo;
    return HojaModerna(
      icono: Icons.point_of_sale_rounded,
      titulo: 'Abrir caja',
      subtitulo: toBeginningOfSentenceCase(
        DateFormat("EEEE d 'de' MMMM · h:mm a", 'es').format(DateTime.now()),
      ),
      pie: cajas == null || cajas.isEmpty
          ? null
          : BotonHoja(
              texto: _yaAbierta ? 'Usar esta caja' : 'Abrir caja',
              icono: _yaAbierta
                  ? Icons.arrow_forward_rounded
                  : Icons.lock_open_rounded,
              cargando: _abriendo,
              onPressed: listo ? _abrir : null,
            ),
      child: _contenido(cajas),
    );
  }

  Widget _contenido(List<CajaFisica>? cajas) {
    if (_errorCarga != null) {
      return _Vacio(
        icono: Icons.wifi_off_rounded,
        titulo: 'No se pudieron cargar las cajas',
        texto: _errorCarga!,
        accion: TextButton.icon(
          onPressed: _cargarCajas,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Reintentar'),
        ),
      );
    }
    if (cajas == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (cajas.isEmpty) {
      return const _Vacio(
        icono: Icons.no_accounts_outlined,
        titulo: 'No tienes cajas asignadas',
        texto:
            'En esta sucursal no hay ninguna caja activa que puedas usar. '
            'Pide que te asignen una en Seguridad › Cajas del panel web.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (cajas.length > 1) ...[
          const _Titulo('¿Qué caja vas a abrir?'),
          const SizedBox(height: 8),
          for (final c in cajas) ...[
            _OpcionCaja(
              caja: c,
              elegida: _elegida?.id == c.id,
              onTap: _abriendo ? null : () => _elegir(c),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
        ],
        if (_elegida != null) ..._detalle(),
        if (_elegida == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Elige una caja para ver su último cierre.',
              style: TextStyle(color: AppColores.textoSecundario),
            ),
          ),
      ],
    );
  }

  List<Widget> _detalle() {
    if (_cargandoInfo || _info == null) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final info = _info!;
    if (_yaAbierta) {
      return [
        _Aviso(
          color: AppColores.exito,
          icono: Icons.check_circle_rounded,
          texto:
              '${_elegida!.nombre} ya tiene un turno abierto. Puedes '
              'seguir cobrando con ella.',
        ),
      ];
    }
    return [
      _TurnoAnterior(info: info),
      const SizedBox(height: 18),
      const _Titulo('Monto inicial en efectivo'),
      const SizedBox(height: 8),
      TextField(
        controller: _monto,
        enabled: !_abriendo,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        decoration: InputDecoration(
          prefixText: 'S/  ',
          helperText: info.montoDejado != null
              ? 'Precargado con lo que dejó el turno anterior'
              : 'El dinero con el que empiezas el turno',
        ),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _observacion,
        enabled: !_abriendo,
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Observación (opcional)',
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 4),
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

class _OpcionCaja extends StatelessWidget {
  final CajaFisica caja;
  final bool elegida;
  final VoidCallback? onTap;

  const _OpcionCaja({required this.caja, required this.elegida, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = AppColores.primario;
    return Material(
      color: elegida ? c.withValues(alpha: 0.08) : AppColores.fondo,
      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
            border: Border.all(
              color: elegida ? c : AppColores.borde,
              width: elegida ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.point_of_sale_outlined, color: c),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caja.nombre,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (caja.codigo.isNotEmpty && caja.codigo != caja.nombre)
                      Text(
                        caja.codigo,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColores.textoSecundario,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                elegida
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: elegida ? c : AppColores.textoSecundario,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TurnoAnterior extends StatelessWidget {
  final InfoApertura info;

  const _TurnoAnterior({required this.info});

  @override
  Widget build(BuildContext context) {
    if (info.cierreAnterior == null && info.cajeroAnterior == null) {
      return const _Aviso(
        color: AppColores.azul,
        icono: Icons.auto_awesome_rounded,
        texto: 'Es el primer turno de esta caja.',
      );
    }
    final cierre = info.cierreAnterior;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColores.fondo,
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
        border: Border.all(color: AppColores.borde),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColores.primario.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.history_rounded, color: AppColores.primario),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Último cierre',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColores.textoSecundario,
                  ),
                ),
                Text(
                  [
                    if (cierre != null)
                      DateFormat("d MMM · h:mm a", 'es').format(cierre),
                    if ((info.cajeroAnterior ?? '').isNotEmpty)
                      info.cajeroAnterior!,
                  ].join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          if (info.montoDejado != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Text(
                  'Dejó',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColores.textoSecundario,
                  ),
                ),
                Text(
                  _soles(info.montoDejado!),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColores.exito,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  final Color color;
  final IconData icono;
  final String texto;

  const _Aviso({required this.color, required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      ),
      child: Row(
        children: [
          Icon(icono, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(height: 1.35, color: AppColores.textoPrincipal),
            ),
          ),
        ],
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
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(icono, size: 44, color: AppColores.textoSecundario),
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
