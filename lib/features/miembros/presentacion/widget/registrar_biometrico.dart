import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/miembros/datos/repositorio_registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';

/// Tras cobrar la membresía: pide al biométrico de la sede la huella o el
/// rostro de quien pagó (y de sus acompañantes 2x1). Igual que
/// RegistrarBiometricoPago.vue del web: solo aparece si la sede tiene un
/// equipo activo que registra a distancia.
class RegistrarBiometrico extends StatefulWidget {
  final List<PersonaBiometrico> personas;

  const RegistrarBiometrico({super.key, required this.personas});

  @override
  State<RegistrarBiometrico> createState() => _RegistrarBiometricoState();
}

class _RegistrarBiometricoState extends State<RegistrarBiometrico> {
  final _repo = RepositorioRegistroMiembro();

  List<(EquipoBiometrico, CapacidadesDriver)> _equipos = const [];
  int? _equipoId;

  /// Lo que ya tiene cada socio en el equipo.
  Map<int, ({bool huella, bool rostro})> _registrados = const {};

  /// Órdenes enviadas en esta pantalla: 'miembro:huella' / 'miembro:rostro'.
  final Set<String> _enviados = {};
  String? _enviando;
  bool _cargando = true;

  (EquipoBiometrico, CapacidadesDriver)? get _actual =>
      _equipos.where((e) => e.$1.id == _equipoId).firstOrNull;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final equipos = await _repo.equiposBiometricos().catchError(
      (_) => <(EquipoBiometrico, CapacidadesDriver)>[],
    );
    if (!mounted) return;
    setState(() {
      _equipos = equipos;
      _equipoId = equipos.isEmpty ? null : equipos.first.$1.id;
      _cargando = false;
    });
    if (equipos.isNotEmpty) _preparar();
  }

  /// El contrato recién cobrado da acceso: se carga a la persona en el equipo
  /// antes de pedirle la huella.
  Future<void> _preparar() async {
    final actual = _actual;
    if (actual == null) return;
    setState(() => _registrados = const {});
    final mapa = await _repo
        .prepararEquipo(actual.$1)
        .catchError((_) => <int, ({bool huella, bool rostro})>{});
    if (mounted && _equipoId == actual.$1.id) {
      setState(() => _registrados = mapa);
    }
  }

  bool _listo(PersonaBiometrico p, bool rostro) {
    final clave = '${p.miembroId}:${rostro ? 'rostro' : 'huella'}';
    final ya = _registrados[p.miembroId];
    return _enviados.contains(clave) ||
        (ya != null && (rostro ? ya.rostro : ya.huella));
  }

  String _texto(PersonaBiometrico p, bool rostro) {
    final nombre = rostro ? 'Rostro' : 'Huella';
    final clave = '${p.miembroId}:${rostro ? 'rostro' : 'huella'}';
    if (_enviando == clave) return 'Enviando…';
    if (_enviados.contains(clave)) return '$nombre pedida';
    final ya = _registrados[p.miembroId];
    if (ya != null && (rostro ? ya.rostro : ya.huella)) {
      return 'Ya tiene ${nombre.toLowerCase()}';
    }
    return nombre;
  }

  Future<void> _enrolar(PersonaBiometrico p, bool rostro) async {
    final actual = _actual;
    if (actual == null) return;
    final que = rostro ? 'el rostro' : 'la huella';
    final clave = '${p.miembroId}:${rostro ? 'rostro' : 'huella'}';
    setState(() => _enviando = clave);
    final error = await _repo
        .enrolar(equipo: actual.$1, miembroId: p.miembroId, rostro: rostro)
        .catchError((_) => 'No se pudo pedir $que');
    if (!mounted) return;
    setState(() {
      _enviando = null;
      if (error == null) _enviados.add(clave);
    });
    mostrarMensaje(
      context,
      error ?? 'El equipo ${actual.$1.nombre} está pidiendo $que de ${p.nombre}.',
      tipo: error == null ? TipoMensaje.exito : TipoMensaje.error,
    );
  }

  @override
  Widget build(BuildContext context) {
    final actual = _actual;
    if (_cargando || actual == null || widget.personas.isEmpty) {
      return const SizedBox.shrink();
    }
    final (equipo, capacidades) = actual;
    return TarjetaApp(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.fingerprint_rounded, color: AppColores.primario, size: 30),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '¿Registrar la huella o el rostro ahora?',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'El equipo lo pedirá en cuanto lo envíes: que la persona se acerque.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColores.textoSecundario,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_equipos.length > 1) ...[
            const SizedBox(height: AppEspaciado.md),
            DropdownButtonFormField<int>(
              initialValue: _equipoId,
              decoration: const InputDecoration(labelText: 'Equipo'),
              items: [
                for (final (e, _) in _equipos)
                  DropdownMenuItem(value: e.id, child: Text(e.nombre)),
              ],
              onChanged: (id) {
                setState(() => _equipoId = id);
                _preparar();
              },
            ),
          ],
          const SizedBox(height: AppEspaciado.sm),
          for (final p in widget.personas) ...[
            const Divider(height: AppEspaciado.md),
            Text(
              p.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: _boton(p, rostro: false)),
                if (capacidades.rostro) ...[
                  const SizedBox(width: AppEspaciado.sm),
                  Expanded(child: _boton(p, rostro: true)),
                ],
              ],
            ),
          ],
          if (!equipo.enLinea) ...[
            const SizedBox(height: AppEspaciado.sm + 4),
            const Row(
              children: [
                Icon(Icons.wifi_off_rounded, size: 16, color: AppColores.advertencia),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'El equipo está desconectado: lo pedirá cuando vuelva a conectarse.',
                    style: TextStyle(fontSize: 12.5, color: AppColores.advertencia),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _boton(PersonaBiometrico p, {required bool rostro}) {
    final listo = _listo(p, rostro);
    final color = listo ? AppColores.exito : AppColores.primario;
    return OutlinedButton.icon(
      onPressed: _enviando != null ? null : () => _enrolar(p, rostro),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color),
        backgroundColor: listo ? AppColores.exito.withValues(alpha: 0.08) : null,
      ),
      icon: Icon(
        listo
            ? Icons.check_rounded
            : (rostro ? Icons.face_retouching_natural : Icons.fingerprint),
        size: 18,
      ),
      label: Text(_texto(p, rostro)),
    );
  }
}
