import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/cliente/datos/repositorio_biometrico_socio.dart';

/// El socio pide al biométrico del gimnasio que capture su huella o su
/// rostro, y luego se acerca al equipo. Solo aparece si el administrador lo
/// permite en su sucursal (Configuración › Asistencia del web); el backend
/// lo vuelve a comprobar al enviar la orden.
class MiBiometricoScreen extends StatefulWidget {
  final RepositorioBiometricoSocio? repo;

  const MiBiometricoScreen({super.key, this.repo});

  @override
  State<MiBiometricoScreen> createState() => _MiBiometricoScreenState();
}

class _MiBiometricoScreenState extends State<MiBiometricoScreen> {
  late final RepositorioBiometricoSocio _repo =
      widget.repo ?? RepositorioBiometricoSocio();

  OpcionesBiometricoSocio? _opciones;
  bool _cargando = true;

  /// 'equipo:huella' / 'equipo:rostro' pedidos en esta pantalla.
  final Set<String> _pedidos = {};
  String? _enviando;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    final opciones = await _repo.opciones().catchError(
      (_) => OpcionesBiometricoSocio.negado,
    );
    if (!mounted) return;
    setState(() {
      _opciones = opciones;
      _cargando = false;
    });
  }

  Future<void> _pedir(EquipoSocio equipo, {required bool rostro}) async {
    final que = rostro ? 'tu rostro' : 'tu huella';
    final ok = await confirmarDialog(
      context,
      titulo: rostro ? 'Registrar rostro' : 'Registrar huella',
      mensaje:
          'El equipo ${equipo.nombre} se pondrá a esperar $que. '
          'Hazlo cuando estés en el gimnasio, frente al equipo.\n\n'
          'Es un dato sensible y se usa solo para validar tu ingreso. Es '
          'opcional: también puedes entrar con tu QR o tu documento. Al '
          'aceptar, autorizas a tu gimnasio a registrarlo.',
      textoConfirmar: 'Acepto',
      icono: rostro ? Icons.face_retouching_natural : Icons.fingerprint,
    );
    if (!ok || !mounted) return;
    final clave = '${equipo.id}:${rostro ? 'rostro' : 'huella'}';
    setState(() => _enviando = clave);
    final error = await _repo
        .registrar(equipo: equipo, rostro: rostro)
        .catchError((_) => 'No se pudo pedir $que');
    if (!mounted) return;
    setState(() {
      _enviando = null;
      if (error == null) _pedidos.add(clave);
    });
    mostrarMensaje(
      context,
      error ??
          (rostro
              ? 'Listo: mira a la cámara de ${equipo.nombre} y sigue sus indicaciones.'
              : 'Listo: pon el dedo en ${equipo.nombre} las veces que te pida.'),
      tipo: error == null ? TipoMensaje.exito : TipoMensaje.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final opciones = _opciones;
    return PantallaApp(
      onRefresh: _cargar,
      espacioAbajo: AppEspaciado.lg,
      children: [
        const CabeceraApp(
          titulo: 'Huella y rostro',
          subtitulo: 'Regístrate en el equipo de entrada del gimnasio',
        ),
        const SizedBox(height: AppEspaciado.md + 4),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 60),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (opciones == null || !opciones.permitido)
          const VacioApp(
            icono: Icons.lock_rounded,
            titulo: 'Tu gimnasio no tiene activada esta opción',
            texto: 'Pide en recepción que registren tu huella o tu rostro.',
          )
        else if (opciones.equipos.isEmpty)
          const VacioApp(
            icono: Icons.fingerprint_rounded,
            titulo: 'No hay equipos disponibles',
            texto:
                'Tu sede no tiene un equipo que permita registrarse desde la app. Pídelo en recepción.',
          )
        else ...[
          _pasos(),
          const SizedBox(height: AppEspaciado.md),
          for (final e in opciones.equipos) ...[
            _tarjetaEquipo(e),
            const SizedBox(height: AppEspaciado.sm + 4),
          ],
        ],
      ],
    );
  }

  Widget _pasos() {
    Widget paso(String n, String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: AppColores.primario.withValues(alpha: 0.12),
            child: Text(
              n,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColores.primario,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 13.5))),
        ],
      ),
    );
    return TarjetaPlana(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          paso('1', 'Ve al gimnasio y párate frente al equipo.'),
          paso('2', 'Toca "Huella" o "Rostro" aquí abajo.'),
          paso('3', 'Sigue lo que te pida el equipo hasta que confirme.'),
        ],
      ),
    );
  }

  Widget _tarjetaEquipo(EquipoSocio e) {
    return TarjetaPlana(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const IconoSuave(Icons.sensor_door_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  e.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppEspaciado.sm + 4),
          if (!e.conContrato)
            const Text(
              'Necesitas una membresía en esta sede para registrarte en este equipo.',
              style: TextStyle(fontSize: 13, color: AppColores.advertencia),
            )
          else
            Row(
              children: [
                Expanded(child: _boton(e, rostro: false)),
                if (e.aceptaRostro) ...[
                  const SizedBox(width: AppEspaciado.sm),
                  Expanded(child: _boton(e, rostro: true)),
                ],
              ],
            ),
          if (e.conContrato && !e.enLinea) ...[
            const SizedBox(height: AppEspaciado.sm + 2),
            const Row(
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  size: 16,
                  color: AppColores.advertencia,
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'El equipo no está conectado ahora: lo pedirá cuando vuelva a conectarse.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColores.advertencia,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _boton(EquipoSocio e, {required bool rostro}) {
    final clave = '${e.id}:${rostro ? 'rostro' : 'huella'}';
    final pedido = _pedidos.contains(clave);
    final yaTiene = rostro ? e.tieneRostro : e.tieneHuella;
    final nombre = rostro ? 'Rostro' : 'Huella';
    final texto = _enviando == clave
        ? 'Enviando…'
        : pedido
        ? '$nombre pedida'
        : yaTiene
        ? 'Volver a registrar'
        : nombre;
    final listo = pedido || yaTiene;
    final color = listo ? AppColores.exito : AppColores.primario;
    return OutlinedButton.icon(
      onPressed: _enviando != null || pedido
          ? null
          : () => _pedir(e, rostro: rostro),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color),
        minimumSize: const Size.fromHeight(48),
        backgroundColor: listo ? AppColores.exito.withValues(alpha: 0.08) : null,
      ),
      icon: Icon(
        listo
            ? Icons.check_rounded
            : (rostro ? Icons.face_retouching_natural : Icons.fingerprint),
        size: 20,
      ),
      label: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}
