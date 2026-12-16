import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

String _num1(double v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

double? _leer(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

/// Una fila de la tabla de metas.
class _FilaMeta {
  final Nutriente nutriente;
  final TextEditingController cantidad;
  String regla;
  String? origen;
  bool editada = false;

  _FilaMeta(this.nutriente, double? valor, this.regla, this.origen)
    : cantidad = TextEditingController(text: valor == null ? '' : _num1(valor));
}

/// Pestaña "Perfil y metas" (como el web): peso, estatura, peso objetivo,
/// sexo, objetivo y actividad; y las metas diarias. Lo sugerido se
/// recalcula al escribir y llena las filas que no se tocaron.
class PerfilMetasSocio extends StatefulWidget {
  final ResumenNutricion resumen;
  final bool gestiona;
  final Future<void> Function() onGuardado;

  const PerfilMetasSocio({
    super.key,
    required this.resumen,
    required this.gestiona,
    required this.onGuardado,
  });

  @override
  State<PerfilMetasSocio> createState() => _PerfilMetasSocioState();
}

class _PerfilMetasSocioState extends State<PerfilMetasSocio> {
  final _repo = RepositorioNutricion();
  final _peso = TextEditingController();
  final _altura = TextEditingController();
  final _pesoObjetivo = TextEditingController();
  String? _sexo;
  String _objetivo = 'mantener';
  int _actividad = 2;
  late List<_FilaMeta> _metas;
  bool _restablecer = false;
  bool _guardando = false;

  PerfilNutricion get _p => widget.resumen.perfil;

  @override
  void initState() {
    super.initState();
    _copiar();
  }

  @override
  void didUpdateWidget(covariant PerfilMetasSocio old) {
    super.didUpdateWidget(old);
    if (!identical(old.resumen, widget.resumen)) {
      _liberarMetas();
      _copiar();
    }
  }

  @override
  void dispose() {
    _peso.dispose();
    _altura.dispose();
    _pesoObjetivo.dispose();
    _liberarMetas();
    super.dispose();
  }

  void _liberarMetas() {
    for (final m in _metas) {
      m.cantidad.dispose();
    }
  }

  void _copiar() {
    _peso.text = _p.peso == null ? '' : _num1(_p.peso!);
    _altura.text = _p.alturaCm == null ? '' : _num1(_p.alturaCm!);
    _pesoObjetivo.text = _p.pesoObjetivo == null ? '' : _num1(_p.pesoObjetivo!);
    _sexo = _p.sexo;
    _objetivo = PerfilNutricion.objetivos.containsKey(_p.objetivo)
        ? _p.objetivo
        : 'mantener';
    _actividad = _p.actividad.clamp(1, 5);
    _restablecer = false;
    final s = _sugerencia;
    _metas = [
      for (final n in Nutriente.todos)
        () {
          final m = widget.resumen.meta(n.clave);
          // Sin metas guardadas todavía: muestra ya las sugeridas.
          final sug = (m == null && s != null) ? s[n.clave] : null;
          return _FilaMeta(
            n,
            m?.cantidad ?? sug?.cantidad,
            m?.regla ?? sug?.regla ?? _reglaPorDefecto(n.clave),
            m?.origen ?? (sug == null ? null : 'auto'),
          );
        }(),
    ];
  }

  static String _reglaPorDefecto(String clave) => switch (clave) {
    'proteina' || 'fibra' => 'minimo',
    'kcal' || 'carbohidrato' => 'rango',
    _ => 'maximo',
  };

  Map<String, MetaNutricion>? get _sugerencia => sugerirMetas(
    peso: _leer(_peso.text),
    alturaCm: _leer(_altura.text),
    edad: _p.edad,
    sexo: _sexo,
    actividad: _actividad,
    objetivo: _objetivo,
  );

  /// Lo sugerido llena las filas que no se tocaron.
  void _recalcular() {
    final s = _sugerencia;
    if (s == null) return;
    for (final m in _metas) {
      final x = s[m.nutriente.clave];
      if (m.editada || m.origen == 'personal' || x == null) continue;
      m.cantidad.text = _num1(x.cantidad);
      m.regla = x.regla;
      m.origen = 'auto';
    }
  }

  void _cambio(VoidCallback f) {
    setState(() {
      f();
      _recalcular();
    });
  }

  void _alCambiarPesoObjetivo() {
    final actual = _leer(_peso.text);
    final meta = _leer(_pesoObjetivo.text);
    _cambio(() {
      if (actual != null && meta != null) {
        _objetivo = objetivoPorPeso(actual, meta);
      }
    });
  }

  void _volverSugeridas() {
    final s = _sugerencia;
    if (s == null) return;
    setState(() {
      for (final m in _metas) {
        final x = s[m.nutriente.clave];
        if (x == null) continue;
        m.cantidad.text = _num1(x.cantidad);
        m.regla = x.regla;
        m.origen = 'auto';
        m.editada = false;
      }
      _restablecer = true;
    });
    mostrarMensaje(
      context,
      'Se pusieron las metas sugeridas: guarda para aplicarlas',
    );
  }

  Future<void> _guardar() async {
    final peso = _leer(_peso.text);
    final altura = _leer(_altura.text);
    final pesoObj = _leer(_pesoObjetivo.text);
    final errores = validarPerfilSocio(
      peso: peso,
      alturaCm: altura,
      pesoObjetivo: pesoObj,
    );
    if (errores.isNotEmpty) {
      mostrarMensaje(context, errores.first, tipo: TipoMensaje.advertencia);
      return;
    }
    // Solo las metas tocadas quedan fijas; el resto sigue sugiriéndose.
    final metas = [
      for (final m in _metas)
        if (m.editada && (_leer(m.cantidad.text) ?? -1) >= 0)
          MetaNutricion(
            clave: m.nutriente.clave,
            cantidad: _leer(m.cantidad.text)!,
            regla: m.regla,
            origen: 'personal',
          ),
    ];
    final id = _p.miembroId;
    setState(() => _guardando = true);
    try {
      // El peso nuevo queda como control de hoy (y llega a Mis medidas).
      if ((peso! - (_p.peso ?? 0)).abs() >= 0.05) {
        await _repo.guardarEvaluacion(
          id,
          fecha: isoFecha(DateTime.now()),
          peso: peso,
        );
      }
      await _repo.guardarPerfil(
        miembroId: id,
        alturaCm: altura!,
        sexo: _sexo,
        objetivo: _objetivo,
        actividad: _actividad,
      );
      await _repo.guardarSeguimiento(
        id,
        pesoObjetivo: pesoObj,
        proximaEvaluacion: _p.proximaEvaluacion,
      );
      if (_restablecer) await _repo.restablecerMetas(id);
      if (metas.isNotEmpty) await _repo.guardarMetas(id, metas);
      if (!mounted) return;
      mostrarMensaje(
        context,
        'Perfil y metas guardados',
        tipo: TipoMensaje.exito,
      );
      await widget.onGuardado();
    } catch (e) {
      if (!mounted) return;
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _numero(
    TextEditingController c,
    String etiqueta,
    String sufijo, {
    String? ayuda,
    VoidCallback? alCambiar,
  }) => TextField(
    controller: c,
    enabled: widget.gestiona,
    onChanged: (_) => alCambiar == null ? _cambio(() {}) : alCambiar(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
    decoration: InputDecoration(
      labelText: etiqueta,
      suffixText: sufijo,
      helperText: ayuda,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final peso = _leer(_peso.text);
    final altura = _leer(_altura.text);
    final imc = peso != null && altura != null && altura > 0
        ? peso / ((altura / 100) * (altura / 100))
        : null;
    final listo = (peso ?? 0) >= 20 && (altura ?? 0) >= 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PortadaNutricion(
          foto: FotosNutricion.metas,
          icono: Icons.flag_rounded,
          chip: 'Perfil y metas',
          alto: 130,
          titulo: imc == null
              ? 'Falta peso y estatura'
              : 'IMC ${imc.toStringAsFixed(1)}',
          detalle: imc == null
              ? 'Con ellos se calculan las metas del día'
              : '${PerfilNutricion.objetivos[_objetivo]} · '
                    '${_p.edad == null ? '' : '${_p.edad} años'}',
        ),
        const SizedBox(height: AppEspaciado.md),
        Row(
          children: [
            Expanded(
              child: _numero(_peso, 'Peso actual', 'kg', ayuda: 'Obligatorio'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _numero(_altura, 'Estatura', 'cm', ayuda: 'Obligatorio'),
            ),
          ],
        ),
        const SizedBox(height: AppEspaciado.sm),
        _numero(
          _pesoObjetivo,
          'Peso objetivo',
          'kg',
          ayuda: 'Cambia el objetivo según suba o baje',
          alCambiar: _alCambiarPesoObjetivo,
        ),
        const SizedBox(height: AppEspaciado.sm),
        Row(
          children: [
            for (final (v, t, i) in [
              ('M', 'Hombre', Icons.male_rounded),
              ('F', 'Mujer', Icons.female_rounded),
            ]) ...[
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ChipApp(
                    texto: t,
                    icono: i,
                    activo: _sexo == v,
                    onTap: widget.gestiona
                        ? () => _cambio(() => _sexo = _sexo == v ? null : v)
                        : null,
                  ),
                ),
              ),
              if (v == 'M') const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: AppEspaciado.sm),
        DropdownButtonFormField<String>(
          key: ValueKey('obj-$_objetivo'),
          initialValue: _objetivo,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Objetivo'),
          items: [
            for (final e in PerfilNutricion.objetivos.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: widget.gestiona
              ? (v) => _cambio(() => _objetivo = v ?? 'mantener')
              : null,
        ),
        const SizedBox(height: AppEspaciado.sm),
        DropdownButtonFormField<int>(
          initialValue: _actividad,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nivel de actividad'),
          items: [
            for (final e in PerfilNutricion.actividades.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: widget.gestiona
              ? (v) => _cambio(() => _actividad = v ?? 2)
              : null,
        ),
        const SizedBox(height: AppEspaciado.lg),
        const TituloSeccion(icono: Icons.flag_rounded, titulo: 'Metas del día'),
        Text(
          listo
              ? 'Lo sugerido se recalcula; lo que edites queda fijo'
              : 'Escribe peso y estatura para sugerirlas',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColores.textoSecundario,
          ),
        ),
        const SizedBox(height: AppEspaciado.sm),
        for (final m in _metas) ...[
          _filaMeta(m, listo),
          const SizedBox(height: 8),
        ],
        if (widget.gestiona && _sugerencia != null)
          Center(
            child: TextButton.icon(
              onPressed: _guardando ? null : _volverSugeridas,
              icon: const Icon(Icons.restore_rounded),
              label: const Text('Volver a las sugeridas'),
            ),
          ),
        if (widget.gestiona) ...[
          const SizedBox(height: AppEspaciado.sm),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_rounded),
              label: const Text('Guardar perfil y metas'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _filaMeta(_FilaMeta m, bool listo) {
    final habilitada = widget.gestiona && listo;
    return TarjetaPlana(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      colorBorde: m.editada ? AppColores.advertencia : null,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.nutriente.nombre,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                Text(
                  m.editada
                      ? 'Editada, sin guardar'
                      : switch (m.origen) {
                          'personal' => 'Fijada por el personal',
                          'auto' => 'Sugerida',
                          _ => 'Sin meta',
                        },
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: m.editada ? FontWeight.w700 : FontWeight.w400,
                    color: m.editada
                        ? AppColores.advertencia
                        : AppColores.textoSecundario,
                  ),
                ),
                DropdownButton<String>(
                  value: m.regla,
                  isDense: true,
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColores.textoPrincipal,
                  ),
                  onChanged: habilitada
                      ? (v) => setState(() {
                          m.regla = v!;
                          m.editada = true;
                        })
                      : null,
                  items: [
                    for (final regla in ['minimo', 'maximo', 'rango'])
                      DropdownMenuItem(
                        value: regla,
                        child: Text(MetaNutricion.nombreRegla(regla)),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 100,
            child: TextField(
              controller: m.cantidad,
              enabled: habilitada,
              textAlign: TextAlign.right,
              onChanged: (_) => setState(() => m.editada = true),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                isDense: true,
                suffixText: m.nutriente.unidad,
                hintText: '—',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
