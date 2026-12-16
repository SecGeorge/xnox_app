import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:xnox_app/features/caja/presentacion/caja_cerrada.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/imagen_red.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/autoregistro/datos/repositorio_autoregistro.dart';
import 'package:xnox_app/features/autoregistro/dominio/registro_pendiente.dart';
import 'package:xnox_app/features/miembros/datos/repositorio_registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';
import 'package:xnox_app/features/miembros/presentacion/screen/cobrar_membresia_screen.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/piezas_registro.dart';

/// Clientes que se inscribieron solos con el QR de recepción (o la app) y
/// esperan que alguien confirme su pago. «Aprobar» crea a la persona si hace
/// falta y abre el cobro de siempre ya llenado; al cobrar queda aprobado y se
/// ofrece registrar su huella. Igual que Clientes › Autorregistro del web.
class AutoregistroScreen extends StatefulWidget {
  const AutoregistroScreen({super.key});

  @override
  State<AutoregistroScreen> createState() => _AutoregistroScreenState();
}

class _AutoregistroScreenState extends State<AutoregistroScreen> {
  final _repo = RepositorioAutoregistro();

  List<RegistroPendiente> _registros = const [];
  bool _cargando = true;
  String? _error;
  int? _preparando;
  Permisos _permisos = Permisos.desde('', 0);

  @override
  void initState() {
    super.initState();
    Permisos.cargar().then((p) {
      if (mounted) setState(() => _permisos = p);
    });
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final lista = await _repo.pendientes();
      if (!mounted) return;
      setState(() {
        _registros = lista;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  Future<void> _aprobar(RegistroPendiente r) async {
    // Igual que el cobro normal: sin caja abierta no se cobra (salvo permiso).
    final abierta = await RepositorioRegistroMiembro().cajaAbierta();
    if (!mounted) return;
    if (!abierta && !_permisos.enRol(PermisosEspeciales.cobrarSinCaja)) {
      final abrio = await avisarCajaCerrada(context, accion: 'aprobar el pago');
      if (!abrio || !mounted) return;
    }

    setState(() => _preparando = r.id);
    CobroAutoregistro cobro;
    try {
      cobro = await _repo.preparar(r.id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _preparando = null);
      await avisar(context, titulo: 'No se pudo aprobar', mensaje: e.toString().replaceFirst('Exception: ', ''));
      return;
    }
    if (!mounted) return;
    setState(() => _preparando = null);

    final cobrado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CobrarMembresiaScreen(
          miembro: MiembroRegistrado(
            id: cobro.miembroId,
            matricula: cobro.matricula,
            nombre: r.nombreCompleto,
            codigo: r.documento,
          ),
          autoregistro: cobro,
          titulo: 'Aprobar autorregistro',
        ),
      ),
    );
    if (!mounted) return;
    if (cobrado == true) {
      mostrarMensaje(context, '${r.nombre} ya es miembro y su pago quedó en caja', tipo: TipoMensaje.exito);
    }
    _cargar();
  }

  Future<void> _descartar(RegistroPendiente r) async {
    final ctrl = TextEditingController();
    final motivo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColores.superficie,
        title: const Text('Descartar registro'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${r.nombreCompleto} · S/ ${r.total.toStringAsFixed(2)}. Sale de la lista y no podrá entrar con este registro.',
              style: const TextStyle(fontSize: 13.5, color: AppColores.textoSecundario),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLength: 255,
              maxLines: 2,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Motivo',
                hintText: 'Ej: no llegó el pago, datos falsos',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text('Descartar', style: TextStyle(color: AppColores.error)),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (motivo == null || !mounted) return;
    try {
      await _repo.descartar(r.id, motivo);
      if (!mounted) return;
      mostrarMensaje(context, 'Registro descartado', tipo: TipoMensaje.exito);
      _cargar();
    } catch (e) {
      if (!mounted) return;
      mostrarMensaje(context, e.toString().replaceFirst('Exception: ', ''), tipo: TipoMensaje.error);
    }
  }

  void _verComprobante(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Center(child: imagenRed(url, fit: BoxFit.contain, cacheWidth: 900)),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _whatsapp(String telefono) async {
    var n = telefono.replaceAll(RegExp(r'\D'), '');
    if (n.length == 9) n = '51$n';
    final ok = await launchUrl(Uri.parse('https://wa.me/$n'), mode: LaunchMode.externalApplication);
    if (!ok && mounted) mostrarMensaje(context, 'No se pudo abrir WhatsApp', tipo: TipoMensaje.error);
  }

  @override
  Widget build(BuildContext context) {
    final vencidos = _registros.where((r) => r.vencido).length;
    return Scaffold(
      backgroundColor: AppColores.fondo,
      body: PantallaApp(
        onRefresh: _cargar,
        children: [
          const CabeceraApp(
            titulo: 'Por aprobar',
            subtitulo: 'Clientes que se inscribieron con el QR',
          ),
          const SizedBox(height: AppEspaciado.md),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            VacioApp(
              icono: Icons.cloud_off_rounded,
              titulo: 'No se pudo cargar',
              texto: _error,
            )
          else if (_registros.isEmpty)
            const VacioApp(
              icono: Icons.how_to_reg_rounded,
              titulo: 'Nada por aprobar',
              texto: 'Cuando un cliente se inscriba con el QR de recepción, aparecerá aquí.',
            )
          else ...[
            if (vencidos > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: AppEspaciado.md),
                child: TarjetaPlana(
                  color: AppColores.error.withValues(alpha: 0.06),
                  colorBorde: AppColores.error.withValues(alpha: 0.35),
                  child: Text(
                    vencidos == 1
                        ? '1 registro pasó el tiempo límite sin confirmar.'
                        : '$vencidos registros pasaron el tiempo límite sin confirmar.',
                    style: TextStyle(color: AppColores.error, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            for (final r in _registros) ...[
              _tarjeta(r),
              const SizedBox(height: AppEspaciado.sm + 4),
            ],
          ],
        ],
      ),
    );
  }

  Widget _tarjeta(RegistroPendiente r) {
    final ocupado = _preparando == r.id;
    final textoAprobar = switch (r.formaPago) {
      'persona' => 'Confirmar S/ ${r.total.toStringAsFixed(2)}',
      'recepcion' => 'Cobrar y aprobar',
      _ => 'Aprobar',
    };
    return TarjetaPlana(
      colorBorde: r.vencido ? AppColores.error.withValues(alpha: 0.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColores.borde,
                backgroundImage: r.foto != null
                    ? ResizeImage(NetworkImage(_repo.urlImagen(r.foto!)), width: 150)
                    : null,
                child: r.foto == null
                    ? Text(r.iniciales, style: TextStyle(fontWeight: FontWeight.w700, color: AppColores.primario))
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.nombreCompleto,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColores.textoPrincipal),
                    ),
                    GestureDetector(
                      onTap: () => _whatsapp(r.telefono),
                      child: Text(
                        'DNI ${r.documento} · ${r.telefono}',
                        style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario),
                      ),
                    ),
                    if (r.yaEsSocio)
                      Text(
                        'Ya es socio (${r.matriculaSocio})',
                        style: const TextStyle(fontSize: 12, color: AppColores.morado),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'S/ ${r.total.toStringAsFixed(2)}',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColores.textoPrincipal),
                  ),
                  Text(
                    r.textoHace,
                    style: TextStyle(
                      fontSize: 12,
                      color: r.vencido ? AppColores.error : AppColores.textoSecundario,
                      fontWeight: r.vencido ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('${r.plan} · inicia ${_fecha(r.fechaInicio)}', style: TextStyle(color: AppColores.textoPrincipal)),
          if (r.montoMatricula > 0)
            Text(
              'Incluye matrícula S/ ${r.montoMatricula.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario),
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                switch (r.formaPago) {
                  'comprobante' => Icons.receipt_long_rounded,
                  'persona' => Icons.payments_outlined,
                  _ => Icons.storefront_outlined,
                },
                size: 18,
                color: AppColores.primario,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(r.textoForma, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
            ],
          ),
          if (r.numeroOperacion != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('N° de operación ${r.numeroOperacion}', style: const TextStyle(fontSize: 12.5)),
            ),
          if (r.nota != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('«${r.nota}»', style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario)),
            ),
          if (r.comprobanteImg != null) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _verComprobante(_repo.urlImagen(r.comprobanteImg!)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: imagenRed(
                  _repo.urlImagen(r.comprobanteImg!),
                  height: 170,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  cacheWidth: 900,
                  errorBuilder: (_, _, _) => const SizedBox(
                    height: 60,
                    child: Center(child: Text('No se pudo cargar el comprobante')),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: ocupado ? null : () => _descartar(r),
                child: const Text('Descartar'),
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: ocupado ? null : () => _aprobar(r),
                icon: ocupado
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColores.sobreRelleno),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: Text(textoAprobar),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColores.relleno,
                  foregroundColor: AppColores.sobreRelleno,
                  side: AppColores.ladoBoton,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _fecha(String iso) {
    if (iso.length < 10) return iso;
    return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
  }
}
