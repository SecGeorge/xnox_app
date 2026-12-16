import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/ejercicios/datos/repositorio_ejercicios.dart';
import 'package:xnox_app/features/ejercicios/dominio/entidades/ejercicio_catalogo.dart';
import 'package:xnox_app/features/ejercicios/presentacion/widget/hoja_agregar_ejercicio.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/formatos.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/hiit.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/metodologia.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/motor_rutina.dart';
import 'package:xnox_app/features/entrenamiento_funcional/presentacion/screen/detalle_plan_screen.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/fuente_rutina.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/formatos_admin.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/hiit_admin.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/rutina_admin.dart';
import 'package:xnox_app/features/rutinas_admin/presentacion/widget/hoja_guia_rutinas.dart';
import 'package:xnox_app/core/widgets/imagen_red.dart';

/// Editor de rutinas, con los mismos datos y la misma forma que el del web:
/// datos de la rutina, la semana (cada día con uno o varios bloques), cada
/// bloque con su metodología y reglas, y cada ejercicio con su grupo
/// muscular, series, repeticiones, peso, descanso, tempo, velocidad y RPE.
///
/// Dónde carga y guarda lo decide [fuente]: el personal guarda en el
/// servidor (rutinas generales o de un socio) y el socio, su rutina propia en
/// el teléfono. Devuelve `true` al Navigator si guardó.
class FormRutinaAdminScreen extends StatefulWidget {
  final FuenteRutina fuente;

  const FormRutinaAdminScreen({super.key, required this.fuente});

  @override
  State<FormRutinaAdminScreen> createState() => _FormRutinaAdminScreenState();
}

class _FormRutinaAdminScreenState extends State<FormRutinaAdminScreen> {
  final _repoEjercicios = RepositorioEjercicios();
  final _nombreCtrl = TextEditingController();
  final _descripcionCtrl = TextEditingController();
  final _objetivoCtrl = TextEditingController();

  RutinaAdmin _rutina = RutinaAdmin();
  String _dia = diasSemana.first;
  bool _cargando = true;
  bool _guardando = false;

  /// Catálogo del gimnasio para elegir ejercicios, y sus grupos musculares.
  List<EjercicioCatalogo> _catalogo = [];
  List<String> _grupos = [];

  /// Restricciones de cada nivel (el backend las aplica al guardar).
  List<ReglaNivel> _reglas = [];

  ReglaNivel? get _regla => _reglas.where((r) => r.nivel == _rutina.nivel).firstOrNull;

  /// Grupo muscular elegido en cada fila de ejercicio (solo filtra la búsqueda).
  final _grupoFila = Map<EjercicioAdmin, String?>.identity();

  /// Sube cuando un cambio masivo (aplicar a todos, cambiar el tipo) reescribe
  /// valores: los campos se reconstruyen con lo nuevo.
  int _version = 0;

  /// Llenado rápido de los bloques por tiempo.
  final _rapido = Map<DiaAdmin, (int, int)>.identity();

  bool get _esEdicion => widget.fuente.rutinaId != null;

  List<DiaAdmin> get _bloquesDelDia =>
      _rutina.dias.where((d) => d.diaSemana == _dia).toList();

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarCatalogo();
    _cargarReglas();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _descripcionCtrl.dispose();
    _objetivoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final rutina = await widget.fuente.cargar();
    if (!mounted) return;
    if (rutina == null) {
      setState(() => _cargando = false);
      mostrarMensaje(context, 'No se pudo cargar la rutina', tipo: TipoMensaje.error);
      return;
    }
    _nombreCtrl.text = rutina.nombre;
    _descripcionCtrl.text = rutina.descripcion;
    _objetivoCtrl.text = rutina.objetivo ?? '';
    final primero = rutina.plan.sesiones.firstOrNull;
    setState(() {
      _rutina = rutina;
      if (primero != null && primero.dia.isNotEmpty) _dia = primero.dia;
      _cargando = false;
    });
  }

  Future<void> _cargarCatalogo() async {
    final res = await Future.wait([_repoEjercicios.listar(), _repoEjercicios.grupos()]);
    if (!mounted) return;
    final catalogo = (res[0] as List<EjercicioCatalogo>?) ?? [];
    // Solo los grupos que tienen ejercicios, más los que traiga el catálogo.
    final conEjercicios = {
      for (final e in catalogo)
        if ((e.grupoMuscular ?? '').trim().isNotEmpty) e.grupoMuscular!.trim(),
    };
    final grupos = [
      for (final g in res[1] as List<String>)
        if (conEjercicios.any((c) => _normalizar(c) == _normalizar(g))) g,
    ];
    for (final c in conEjercicios) {
      if (!grupos.any((g) => _normalizar(g) == _normalizar(c))) grupos.add(c);
    }
    setState(() {
      _catalogo = catalogo;
      _grupos = grupos;
    });
  }

  Future<void> _cargarReglas() async {
    final reglas = await widget.fuente.reglas();
    if (mounted) setState(() => _reglas = reglas);
  }

  /// Lo que se puede elegir en un bloque: lo acotan su tipo, el nivel de la
  /// rutina y el grupo de la fila. Lo sin clasificar siempre se ofrece.
  List<EjercicioCatalogo> _catalogoPara(DiaAdmin b, String? grupo) {
    final regla = _regla;
    final tipo = b.metodologia.tipoEjercicio;
    final lista = _catalogo
        .where((x) =>
            (grupo == null || _normalizar(x.grupoMuscular ?? '') == _normalizar(grupo)) &&
            (tipo == null || x.tipo == null || x.tipo == tipo) &&
            (regla == null || regla.permite(nivel: x.nivel, tipo: x.tipo)))
        .toList();
    if (!b.esHiit || grupo != null) return lista;
    // En HIIT primero los ejercicios de cuerpo completo y cardio.
    final sugeridos = Hiit.grupos.map(_normalizar).toSet();
    int orden(EjercicioCatalogo x) => sugeridos.contains(_normalizar(x.grupoMuscular ?? '')) ? 0 : 1;
    return lista..sort((a, c) => orden(a).compareTo(orden(c)));
  }

  /// Ejercicios del día que consumen su máximo (sin calentamiento ni movilidad).
  int get _cuentaDelDia => _bloquesDelDia
      .where((b) => !b.metodologia.sinLimite)
      .fold(0, (s, b) => s + b.ejercicios.where((e) => e.nombre.trim().isNotEmpty).length);

  /// "Glúteo " -> "gluteo" para comparar sin tildes ni mayúsculas.
  static String _normalizar(String t) {
    const con = 'áéíóúüñ';
    const sin = 'aeiouun';
    final b = StringBuffer();
    for (final c in t.toLowerCase().trim().split('')) {
      final i = con.indexOf(c);
      b.write(i == -1 ? c : sin[i]);
    }
    return b.toString();
  }

  void _volcarDatos() {
    _rutina.nombre = _nombreCtrl.text.trim();
    _rutina.descripcion = _descripcionCtrl.text.trim();
    final obj = _objetivoCtrl.text.trim();
    _rutina.objetivo = obj.isEmpty ? null : obj;
  }

  // ------------------------------------------------------------ Bloques
  void _agregarBloque(String tipo) {
    final m = Metodologia.de(tipo);
    final bloque = DiaAdmin.nuevo(_dia, tipo)
      ..ejercicios.add(EjercicioAdmin(nombre: '')..completarPara(m));
    setState(() {
      _insertarAlFinalDelDia(bloque);
      _prepararBloque(bloque);
    });
  }

  /// Valores de partida según el tipo, el nivel de la rutina y el lugar en el día.
  void _prepararBloque(DiaAdmin b) {
    switch (b.tipo) {
      case Hiit.tipo:
        _prepararHiit(b);
      case 'EMOM':
        b
          ..aplicarProtocoloEmom(Emom.porNivel(_rutina.nivel))
          ..aplicarRpe(Emom.rpe);
      case 'AMRAP':
        b
          ..aplicarProtocoloAmrap(Amrap.porNivel(_rutina.nivel))
          ..aplicarRpe(Amrap.rpe);
      case 'MOVILIDAD':
        final delDia = _rutina.dias.where((d) => d.diaSemana == b.diaSemana).toList();
        b.aplicarModoMovilidad(b.modoSegunPosicion(delDia));
    }
  }

  /// HIIT nuevo: el protocolo del nivel de la rutina, RPE 8 y recuperación activa.
  void _prepararHiit(DiaAdmin b) {
    b.aplicarProtocolo(Hiit.porNivel(_rutina.nivel));
    b.aplicarRpe(Hiit.rpe);
    b.recuperacion ??= 'ACTIVA';
  }

  /// Calentamiento antes del HIIT y vuelta a la calma al final del día.
  void _agregarPreparacion(DiaAdmin b) {
    setState(() {
      _rutina.dias.insert(_rutina.dias.indexOf(b), _vincular(calentamientoHiit(b.diaSemana)));
      final delDia = _rutina.dias.where((d) => d.diaSemana == b.diaSemana).toList();
      if (delDia.last.tipo != 'MOVILIDAD') {
        _rutina.dias.insert(_rutina.dias.indexOf(delDia.last) + 1, _vincular(vueltaCalmaHiit(b.diaSemana)));
      }
      _version++;
    });
    mostrarMensaje(context, 'Calentamiento y vuelta a la calma agregados', tipo: TipoMensaje.exito);
  }

  /// Los ejercicios de la plantilla toman la foto del catálogo si existen.
  DiaAdmin _vincular(DiaAdmin b) {
    for (final e in b.ejercicios) {
      final c = _catalogo.where((x) => _normalizar(x.nombre) == _normalizar(e.nombre)).firstOrNull;
      if (c != null) {
        e
          ..catalogoId = c.id
          ..imagenUrl = c.imagenUrl
          ..videoUrl = c.videoUrl;
      }
    }
    return b;
  }

  /// Series de un bloque (ej. 3 Tabatas con 1 min entre cada uno).
  Future<void> _repetirBloque(DiaAdmin b) async {
    final veces = TextEditingController(text: '3');
    final descanso = TextEditingController(text: '60');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Repetir el bloque'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: veces,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _decoracion(sufijo: 'veces'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: descanso,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _decoracion(sufijo: 's entre series'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Repetir')),
        ],
      ),
    );
    final n = (int.tryParse(veces.text) ?? 0).clamp(0, 10);
    final pausa = int.tryParse(descanso.text) ?? 0;
    veces.dispose();
    descanso.dispose();
    if (ok != true || n < 2 || !mounted) return;
    setState(() {
      final descansoFinal = b.descansoBloqueSeg;
      final base = (b.nombre ?? '').trim().isEmpty ? 'Serie' : b.nombre!.trim();
      if ((b.nombre ?? '').trim().isEmpty) b.nombre = 'Serie 1';
      var anterior = b;
      for (var i = 2; i <= n; i++) {
        anterior.descansoBloqueSeg = pausa > 0 ? pausa : null;
        final copia = b.copia()
          ..nombre = '$base $i'
          ..descansoBloqueSeg = descansoFinal;
        _rutina.dias.insert(_rutina.dias.indexOf(anterior) + 1, copia);
        anterior = copia;
      }
      _version++;
    });
  }

  /// Lo pone después del último bloque de su día (al guardar se ordena la
  /// semana; dentro del día manda este orden).
  void _insertarAlFinalDelDia(DiaAdmin bloque) {
    final ultimo = _rutina.dias.lastIndexWhere((d) => d.diaSemana == bloque.diaSemana);
    _rutina.dias.insert(ultimo == -1 ? _rutina.dias.length : ultimo + 1, bloque);
  }

  void _moverBloque(DiaAdmin bloque, int delta) {
    final delDia = _bloquesDelDia;
    final j = delDia.indexOf(bloque) + delta;
    if (j < 0 || j >= delDia.length) return;
    final otro = delDia[j];
    final a = _rutina.dias.indexOf(bloque);
    final b = _rutina.dias.indexOf(otro);
    setState(() {
      _rutina.dias[a] = otro;
      _rutina.dias[b] = bloque;
    });
  }

  void _moverADia(DiaAdmin bloque, String dia) {
    if (dia == bloque.diaSemana) return;
    setState(() {
      _rutina.dias.remove(bloque);
      bloque.diaSemana = dia;
      _insertarAlFinalDelDia(bloque);
      _dia = dia;
    });
  }

  Future<void> _elegirDia(DiaAdmin b) async {
    final d = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColores.superficie,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text('Mover el bloque a…', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              for (final d in diasSemana)
                ListTile(
                  leading: Icon(
                    d == b.diaSemana ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: AppColores.primario,
                  ),
                  title: Text(d),
                  onTap: () => Navigator.pop(c, d),
                ),
            ],
          ),
        ),
      ),
    );
    if (d != null && mounted) _moverADia(b, d);
  }

  void _duplicarDia(String destino) {
    setState(() {
      for (final b in _bloquesDelDia) {
        _insertarAlFinalDelDia(b.copia(dia: destino));
      }
      _dia = destino;
    });
    mostrarMensaje(context, '$_dia copiado', tipo: TipoMensaje.exito);
  }

  void _aplicarATodos(DiaAdmin b) {
    final (trabajo, descanso) = _rapido[b] ?? (30, 15);
    setState(() {
      for (final e in b.ejercicios) {
        if (trabajo > 0) e.trabajoSeg = trabajo;
        if (b.metodologia.usa(CampoMetodologia.descanso)) {
          e.descansoSeg = descanso > 0 ? descanso : null;
        }
      }
      _version++;
    });
  }

  Future<void> _guardar() async {
    _volcarDatos();
    if (_rutina.nombre.isEmpty) {
      mostrarMensaje(context, 'El nombre de la rutina es obligatorio', tipo: TipoMensaje.advertencia);
      return;
    }
    // Como en el web: las filas sin nombre y los bloques vacíos no se guardan.
    for (final d in _rutina.dias) {
      d.ejercicios.removeWhere((e) => e.nombre.trim().isEmpty);
    }
    _rutina.dias.removeWhere((d) => d.ejercicios.isEmpty);
    if (_rutina.dias.isEmpty) {
      setState(() {});
      mostrarMensaje(context, 'Agrega al menos un ejercicio con nombre', tipo: TipoMensaje.advertencia);
      return;
    }
    final error = MotorRutina.validar(_rutina.plan);
    if (error != null) {
      setState(() {});
      mostrarMensaje(context, error, tipo: TipoMensaje.advertencia);
      return;
    }

    setState(() => _guardando = true);
    final err = await widget.fuente.guardar(_rutina);
    if (!mounted) return;
    setState(() => _guardando = false);
    if (err == null) {
      mostrarMensaje(context, 'Rutina guardada correctamente', tipo: TipoMensaje.exito);
      Navigator.of(context).pop(true);
    } else {
      mostrarMensaje(context, err, tipo: TipoMensaje.error);
    }
  }

  void _vistaPrevia() {
    _volcarDatos();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetallePlanScreen(
          plan: _rutina.plan,
          descripcion: _rutina.descripcion,
          textoIniciar: 'Probar',
        ),
      ),
    );
  }

  // ------------------------------------------------- Elegir un ejercicio
  /// Busca en el catálogo por grupo muscular (se elige en la misma hoja) o
  /// deja escribir el nombre a mano; también permite crear uno con fotos.
  Future<void> _elegirEjercicio(DiaAdmin b, EjercicioAdmin e) async {
    final grupo = _grupoDe(e);
    final elegido = await showModalBottomSheet<_Elegido>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColores.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (c) => _HojaElegirEjercicio(
        catalogo: _catalogoPara(b, null),
        grupos: _grupos,
        grupo: grupo,
        inicial: e.nombre,
      ),
    );
    if (elegido == null || !mounted) return;
    _grupoFila[e] = elegido.grupo;
    if (elegido.crearNuevo) {
      final nuevo = await mostrarHojaAgregarEjercicio(context);
      if (nuevo == null || !mounted) return;
      setState(() {
        e
          ..nombre = nuevo.nombre
          ..catalogoId = nuevo.catalogoId
          ..imagenUrl = nuevo.imagenUrl
          ..videoUrl = nuevo.videoUrl;
      });
      _cargarCatalogo();
      return;
    }
    setState(() {
      e.nombre = elegido.nombre;
      final c = elegido.catalogo;
      e.catalogoId = c?.id;
      e.imagenUrl = c?.imagenUrl;
      e.videoUrl = c?.videoUrl;
    });
  }

  /// Grupo de la fila: el elegido o, si no, el del ejercicio del catálogo.
  String? _grupoDe(EjercicioAdmin e) {
    if (_grupoFila.containsKey(e)) return _grupoFila[e];
    if (e.catalogoId == null) return null;
    final c = _catalogo.where((x) => x.id == e.catalogoId).firstOrNull;
    final g = c?.grupoMuscular;
    if (g == null) return null;
    return _grupos.where((x) => _normalizar(x) == _normalizar(g)).firstOrNull;
  }

  // ----------------------------------------------------------------- UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColores.fondo,
      bottomNavigationBar: _cargando
          ? null
          : PieBoton(
              texto: 'Guardar rutina',
              icono: Icons.save_outlined,
              cargando: _guardando,
              onPressed: _guardar,
            ),
      body: SafeArea(
        bottom: false,
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(AppEspaciado.md),
                children: [
                  CabeceraApp(
                    titulo: _esEdicion ? 'Editar rutina' : 'Nueva rutina',
                    subtitulo: widget.fuente.descripcion,
                    acciones: [
                      IconButton(
                        tooltip: '¿Cómo se usa cada tipo?',
                        icon: const Icon(Icons.help_outline_rounded),
                        onPressed: () => mostrarGuiaRutinas(context),
                      ),
                      IconButton(
                        tooltip: 'Vista previa',
                        icon: const Icon(Icons.visibility_outlined),
                        onPressed: _rutina.dias.isEmpty ? null : _vistaPrevia,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppEspaciado.md),
                  _resumen(),
                  const SizedBox(height: AppEspaciado.md),
                  _seccion(
                    Icons.assignment_outlined,
                    'Datos de la rutina',
                    child: _datos(),
                  ),
                  const SizedBox(height: AppEspaciado.md),
                  _seccion(
                    Icons.calendar_view_week_rounded,
                    'Semana de entrenamiento',
                    sub: 'Elige un día y arma su sesión con uno o varios bloques.',
                    child: _semana(),
                  ),
                  const SizedBox(height: AppEspaciado.md),
                  for (final b in _bloquesDelDia) ...[
                    _tarjetaBloque(b),
                    const SizedBox(height: AppEspaciado.md),
                  ],
                  _seccion(
                    Icons.add_rounded,
                    '${_bloquesDelDia.isEmpty ? 'Agregar el primer bloque del' : 'Agregar otro bloque al'} ${_dia.toLowerCase()}',
                    child: _tipos(),
                  ),
                  const SizedBox(height: AppEspaciado.lg),
                ],
              ),
      ),
    );
  }

  // ------------------------------------------------------- Piezas comunes
  Widget _seccion(IconData icono, String titulo, {String? sub, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(AppEspaciado.md),
      decoration: BoxDecoration(
        color: AppColores.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColores.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColores.primario.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icono, size: 17, color: AppColores.primario),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColores.primario,
                  ),
                ),
              ),
            ],
          ),
          if (sub != null) ...[
            const SizedBox(height: 6),
            Text(sub, style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _etiqueta(String texto, {int lineas = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      texto.toUpperCase(),
      maxLines: lineas,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
        color: AppColores.textoSecundario,
      ),
    ),
  );

  /// Campo relleno, sin borde: el mismo estilo de los campos del web.
  InputDecoration _decoracion({String? hint, String? prefijo, String? sufijo, IconData? icono}) {
    final borde = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: AppColores.fondo,
      hintText: hint,
      hintStyle: const TextStyle(color: AppColores.textoSecundario, fontSize: 14),
      prefixText: prefijo,
      suffixText: sufijo,
      suffixStyle: const TextStyle(fontSize: 12, color: AppColores.textoSecundario),
      prefixIcon: icono == null ? null : Icon(icono, size: 18, color: AppColores.textoSecundario),
      prefixIconConstraints: const BoxConstraints(minWidth: 36),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
      border: borde,
      enabledBorder: borde,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColores.primario, width: 1.4),
      ),
    );
  }

  int? _ent(String v) {
    final n = int.tryParse(v);
    return n == null || n <= 0 ? null : n;
  }

  /// Campo numérico chico con su etiqueta arriba (series, reps, tiempos...).
  Widget _numero(
    Object dueno,
    String campo,
    String etiqueta,
    num? valor,
    ValueChanged<String> onChanged, {
    String? sufijo,
    String? prefijo,
    bool decimal = false,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _etiqueta(etiqueta, lineas: 2),
          TextFormField(
            key: ValueKey('${identityHashCode(dueno)}-$campo-$_version'),
            initialValue: valor == null || valor == 0 ? '' : PlanEjercicio.formatoKg(valor.toDouble()),
            keyboardType: TextInputType.numberWithOptions(decimal: decimal),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.]' : r'[0-9]')),
            ],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            decoration: _decoracion(hint: '—', sufijo: sufijo, prefijo: prefijo),
            onChanged: (v) {
              onChanged(v);
              setState(() {});
            },
          ),
        ],
      ),
    );
  }

  /// Tarjetas de opción, dos por fila a todo el ancho.
  Widget _dosColumnas(List<Widget> hijos) => LayoutBuilder(
    builder: (_, r) {
      final ancho = (r.maxWidth - 6) / 2;
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final h in hijos) SizedBox(width: ancho, child: h)],
      );
    },
  );

  /// Campos en columnas del mismo ancho, alineados por abajo. Reparte las
  /// filas parejas: 5 campos en 3 columnas quedan 3 + 2, no 4 + 1.
  Widget _grilla(List<Widget> campos, {int columnas = 4}) {
    if (campos.isEmpty) return const SizedBox.shrink();
    final filas = (campos.length / columnas).ceil();
    final porFila = (campos.length / filas).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var f = 0; f < filas; f++) ...[
          if (f > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var k = 0; k < porFila; k++) ...[
                if (k > 0) const SizedBox(width: 8),
                Expanded(
                  child: f * porFila + k < campos.length ? campos[f * porFila + k] : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  // --------------------------------------------------------------- Resumen
  Widget _resumen() {
    final plan = _rutina.plan;
    final m = plan.metodologia;
    final duracion = MotorRutina.duracionEstimada(plan);
    final dias = plan.sesiones.length;
    final ejercicios = _rutina.dias.fold<int>(
      0,
      (s, b) => s + b.ejercicios.where((e) => e.nombre.trim().isNotEmpty).length,
    );
    Widget cifra(int n, String texto) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              '$n',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
            ),
            Text(texto, style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.75))),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(AppEspaciado.md),
      decoration: BoxDecoration(
        gradient: AppColores.degradadoRelleno,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(m.icono, size: 14, color: Colors.white),
                const SizedBox(width: 5),
                Text(
                  m.texto,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            duracion > 0 ? formatoDuracion(duracion) : '—',
            style: const TextStyle(
              fontSize: 32,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          Text(
            'duración estimada del día más largo',
            style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              cifra(dias, dias == 1 ? 'día' : 'días'),
              const SizedBox(width: 8),
              cifra(_rutina.dias.length, _rutina.dias.length == 1 ? 'bloque' : 'bloques'),
              const SizedBox(width: 8),
              cifra(ejercicios, ejercicios == 1 ? 'ejercicio' : 'ejercicios'),
            ],
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------- Datos
  Widget _datos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _etiqueta('Nombre de la rutina *'),
        TextField(
          controller: _nombreCtrl,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontWeight: FontWeight.w600),
          decoration: _decoracion(hint: 'Ej. Semana quema grasa'),
        ),
        const SizedBox(height: 12),
        _etiqueta('Nivel'),
        _niveles(),
        if (_regla != null) ...[
          const SizedBox(height: 6),
          Text(
            _regla!.resumen,
            style: const TextStyle(fontSize: 12, color: AppColores.textoSecundario),
          ),
        ],
        const SizedBox(height: 12),
        _etiqueta('Objetivo'),
        TextField(
          controller: _objetivoCtrl,
          textCapitalization: TextCapitalization.sentences,
          decoration: _decoracion(hint: 'Ej. Resistencia, fuerza, bajar de peso', icono: Icons.track_changes_rounded),
        ),
        const SizedBox(height: 12),
        _etiqueta('Descripción'),
        TextField(
          controller: _descripcionCtrl,
          textCapitalization: TextCapitalization.sentences,
          maxLines: 2,
          minLines: 1,
          decoration: _decoracion(hint: 'Opcional'),
        ),
      ],
    );
  }

  /// Principiante / Intermedio / Avanzado; tocar el elegido lo quita.
  Widget _niveles() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColores.fondo,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final n in nivelesRutina.entries)
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _rutina.nivel = _rutina.nivel == n.key ? null : n.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _rutina.nivel == n.key ? AppColores.superficie : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: _rutina.nivel == n.key
                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 4, offset: const Offset(0, 1))]
                        : null,
                  ),
                  child: Text(
                    n.value,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _rutina.nivel == n.key ? AppColores.primario : AppColores.textoSecundario,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- Semana
  Widget _semana() {
    final sesiones = {for (final s in _rutina.plan.sesiones) s.dia: s};
    final delDia = _bloquesDelDia;
    final sesion = sesiones[_dia];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final d in diasSemana) ...[
              Expanded(child: _chipDia(d, sesiones[d]?.duracion ?? 0)),
              if (d != diasSemana.last) const SizedBox(width: 4),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: AppColores.borde),
        const SizedBox(height: 12),
        // Barra del día elegido.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              _dia,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColores.primario),
            ),
            Text(
              sesion == null
                  ? 'Día de descanso: agrega un bloque abajo'
                  : '${delDia.length} ${delDia.length == 1 ? 'bloque' : 'bloques'} · ~${formatoDuracion(sesion.duracion)}',
              style: const TextStyle(fontSize: 13, color: AppColores.textoSecundario),
            ),
            if (_regla?.maxEjerciciosDia != null)
              Text(
                '$_cuentaDelDia de ${_regla!.maxEjerciciosDia} ejercicios',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _cuentaDelDia > _regla!.maxEjerciciosDia! ? AppColores.error : AppColores.primario,
                ),
              ),
          ],
        ),
        if (delDia.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: PopupMenuButton<String>(
                  onSelected: _duplicarDia,
                  itemBuilder: (_) => [
                    for (final d in diasSemana.where((x) => x != _dia))
                      PopupMenuItem(value: d, child: Text(d)),
                  ],
                  child: _botonSuave(Icons.copy_all_rounded, 'Duplicar en…', AppColores.primario),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _rutina.dias.removeWhere((b) => b.diaSemana == _dia)),
                  child: _botonSuave(Icons.event_busy_rounded, 'Dejar de descanso', AppColores.error),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _botonSuave(IconData icono, String texto, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icono, size: 15, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }

  /// "1h38" o "26m": cabe en la tira de días del teléfono.
  static String _corto(int seg) {
    if (seg <= 0) return '';
    final min = (seg / 60).round();
    if (min < 60) return '${min}m';
    final m = min % 60;
    return '${min ~/ 60}h${m == 0 ? '' : m.toString().padLeft(2, '0')}';
  }

  Widget _chipDia(String d, int duracion) {
    final bloques = _rutina.dias.where((b) => b.diaSemana == d).toList();
    final activo = d == _dia;
    final vacio = bloques.isEmpty;
    final colorTexto = activo
        ? AppColores.sobreRelleno
        : vacio
        ? AppColores.textoSecundario
        : AppColores.primario;
    return GestureDetector(
      onTap: () => setState(() => _dia = d),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          gradient: activo ? AppColores.degradadoRelleno : null,
          color: activo ? null : (vacio ? AppColores.fondo : AppColores.superficie),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: activo ? Colors.transparent : AppColores.borde),
        ),
        child: Column(
          children: [
            FittedBox(
              child: Text(
                d.substring(0, 3),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: colorTexto),
              ),
            ),
            const SizedBox(height: 3),
            SizedBox(
              height: 14,
              child: vacio
                  ? Icon(Icons.bedtime_outlined, size: 12, color: colorTexto.withValues(alpha: 0.6))
                  : FittedBox(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final b in bloques.take(3))
                            Icon(
                              b.metodologia.icono,
                              size: 12,
                              color: activo ? AppColores.sobreRelleno : b.metodologia.color,
                            ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              child: Text(
                vacio ? 'Desc.' : _corto(duracion),
                style: TextStyle(fontSize: 10.5, color: colorTexto.withValues(alpha: 0.85)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Bloque
  Widget _tarjetaBloque(DiaAdmin b) {
    final m = b.metodologia;
    final delDia = _bloquesDelDia;
    final i = delDia.indexOf(b);
    final ultimo = i == delDia.length - 1;
    final duracion = MotorRutina.duracionBloque(b.plan);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColores.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColores.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: m.color),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Número del bloque en el día y su duración.
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'BLOQUE ${i + 1} · ${b.diaSemana.toUpperCase()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: m.color,
                        ),
                      ),
                    ),
                    Icon(Icons.timer_outlined, size: 14, color: AppColores.primario),
                    const SizedBox(width: 3),
                    Text(
                      duracion > 0 ? '~${formatoDuracion(duracion)}' : '—',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColores.primario),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Metodología y acciones.
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('${identityHashCode(b)}-tipo-$_version'),
                        initialValue: b.tipo,
                        isExpanded: true,
                        decoration: _decoracion(),
                        // Sobre el estilo del tema: el desplegable no lo hereda solo.
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColores.primario,
                        ),
                        items: [
                          for (final t in Metodologia.todas)
                            DropdownMenuItem(
                              value: t.valor,
                              child: Row(
                                children: [
                                  Icon(t.icono, size: 16, color: t.color),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(t.texto, overflow: TextOverflow.ellipsis)),
                                ],
                              ),
                            ),
                        ],
                        onChanged: (t) {
                          if (t == null) return;
                          setState(() {
                            b.cambiarTipo(t);
                            _prepararBloque(b);
                            _version++;
                          });
                        },
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded, color: AppColores.textoSecundario),
                      onSelected: (v) {
                        switch (v) {
                          case 'subir':
                            _moverBloque(b, -1);
                          case 'bajar':
                            _moverBloque(b, 1);
                          case 'mover':
                            _elegirDia(b);
                          case 'duplicar':
                            setState(() {
                              final c = b.copia()..nombre = b.nombre == null ? null : '${b.nombre} (copia)';
                              _rutina.dias.insert(_rutina.dias.indexOf(b) + 1, c);
                            });
                          case 'quitar':
                            setState(() => _rutina.dias.remove(b));
                          case 'ayuda':
                            mostrarGuiaRutinas(context, tipo: b.tipo);
                        }
                      },
                      itemBuilder: (_) => [
                        if (i > 0) const PopupMenuItem(value: 'subir', child: Text('Subir bloque')),
                        if (!ultimo) const PopupMenuItem(value: 'bajar', child: Text('Bajar bloque')),
                        PopupMenuItem(value: 'ayuda', child: Text('¿Cómo se usa ${m.texto}?')),
                        const PopupMenuItem(value: 'mover', child: Text('Mover a otro día')),
                        const PopupMenuItem(value: 'duplicar', child: Text('Duplicar bloque')),
                        const PopupMenuItem(
                          value: 'quitar',
                          child: Text('Quitar bloque', style: TextStyle(color: AppColores.error)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Nombre del bloque (opcional).
                TextFormField(
                  key: ValueKey('${identityHashCode(b)}-nombre'),
                  initialValue: b.nombre ?? '',
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoracion(
                    hint: 'Nombre (opcional): ${MotorRutina.nombreBloque(DiaAdmin.nuevo(b.diaSemana, b.tipo).plan, i)}',
                    icono: Icons.edit_outlined,
                  ),
                  onChanged: (v) => b.nombre = v.trim().isEmpty ? null : v.trim(),
                ),
                // HIIT: protocolo e intervalo único del bloque.
                if (b.esHiit) ...[
                  const SizedBox(height: 10),
                  _panelHiit(b, ultimo),
                ],
                // Reglas de la metodología.
                if (b.tipo == 'EMOM') ...[
                  const SizedBox(height: 10),
                  _panelEmom(b, ultimo),
                ],
                if (b.tipo == 'AMRAP') ...[
                  const SizedBox(height: 10),
                  _panelAmrap(b, ultimo),
                ],
                if (b.tipo == 'MOVILIDAD') ...[
                  const SizedBox(height: 10),
                  _panelMovilidad(b, ultimo),
                ],
                if ((!m.esSeries || !ultimo) && !b.esHiit && !m.conPanel) ...[
                  const SizedBox(height: 10),
                  _grilla(columnas: 3, [
                    if (m.usa(CampoMetodologia.rondas))
                      _numero(b, 'rondas', m.etiquetaRondas, b.rondas, (v) => b.rondas = _ent(v) ?? 1),
                    if (m.usa(CampoMetodologia.descansoRonda))
                      _numero(b, 'dr', 'Descanso entre rondas', b.descansoRondaSeg,
                          (v) => b.descansoRondaSeg = _ent(v), sufijo: 's'),
                    if (m.usa(CampoMetodologia.tiempoLimite))
                      _numero(b, 'tl', 'Tiempo límite', b.tiempoLimiteSeg == null ? null : b.tiempoLimiteSeg! ~/ 60,
                          (v) => b.tiempoLimiteSeg = _ent(v) == null ? null : _ent(v)! * 60, sufijo: 'min'),
                    if (m.usa(CampoMetodologia.intervalo))
                      _numero(b, 'int', 'Intervalo', b.intervaloSeg, (v) => b.intervaloSeg = _ent(v), sufijo: 's'),
                    if (!ultimo)
                      _numero(b, 'db', 'Descanso al terminar el bloque', b.descansoBloqueSeg,
                          (v) => b.descansoBloqueSeg = _ent(v), sufijo: 's'),
                  ]),
                ],
                if (m.usa(CampoMetodologia.trabajo) && !b.esHiit && !m.conPanel) ...[
                  const SizedBox(height: 10),
                  _aplicarATodosBarra(b),
                ],
                const SizedBox(height: 12),
                for (var k = 0; k < b.ejercicios.length; k++) ...[
                  _filaEjercicio(b, k),
                  const SizedBox(height: 8),
                ],
                if (b.ejercicios.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Text('Sin ejercicios. Agrega uno abajo.', style: TextStyle(color: AppColores.textoSecundario)),
                    ),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: AppColores.borde, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => setState(() {
                    final nuevo = EjercicioAdmin(nombre: '')..completarPara(m);
                    if (b.esHiit) {
                      // Entra con el mismo intervalo y esfuerzo que el resto del bloque.
                      final i = b.intervaloHiit;
                      // Si las vueltas siguen siendo las del protocolo, se reajustan
                      // para conservar sus intervalos (Tabata = 8 con 1 o 2 ejercicios).
                      final protocolo = Hiit.protocolo(b.protocoloHiit);
                      final delProtocolo = protocolo != null && b.rondas == b.vueltasPara(protocolo.intervalos);
                      b.ejercicios.add(nuevo);
                      if (delProtocolo) {
                        final v = (protocolo.intervalos / b.ejercicios.length).round();
                        b.rondas = v < 1 ? 1 : v;
                        _version++;
                      }
                      b.aplicarIntervalo(i.trabajo > 0 ? i.trabajo : nuevo.trabajoSeg, i.recuperacion > 0 ? i.recuperacion : nuevo.descansoSeg);
                      nuevo.rpe = i.rpe;
                    } else {
                      // Igual que el resto del bloque: esfuerzo y, en movilidad, el modo.
                      final primero = b.ejercicios.firstOrNull;
                      if (primero != null && !m.esSeries) {
                        nuevo.rpe = primero.rpe;
                        if (b.tipo == 'MOVILIDAD') {
                          nuevo
                            ..trabajoSeg = primero.trabajoSeg
                            ..repeticiones = primero.repeticiones
                            ..descansoSeg = primero.descansoSeg
                            ..porLado = primero.porLado;
                        }
                      }
                      b.ejercicios.add(nuevo);
                    }
                  }),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text('Agregar ${m.etiquetaEjercicio.toLowerCase()}'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------- Paneles de EMOM, AMRAP, Movilidad
  Widget _panel(DiaAdmin b, List<Widget> hijos) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: b.metodologia.color.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: b.metodologia.color.withValues(alpha: 0.2)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
  );

  /// Tarjetas para elegir protocolo o modo, con la explicación del elegido.
  List<Widget> _opciones(
    DiaAdmin b,
    String titulo,
    List<({String valor, String texto, String dato, String pie, String ayuda})> opciones,
    String? actual,
    void Function(String valor) elegir,
  ) {
    final color = b.metodologia.color;
    final elegida = opciones.where((o) => o.valor == actual).firstOrNull;
    return [
      _etiqueta(titulo),
      _dosColumnas([
          for (final o in [...opciones, (valor: '', texto: 'Personalizado', dato: 'tus tiempos', pie: '', ayuda: '')])
            GestureDetector(
              onTap: o.valor.isEmpty
                  ? null
                  : () => setState(() {
                        elegir(o.valor);
                        _version++;
                      }),
              child: Container(
                padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                decoration: BoxDecoration(
                  color: AppColores.superficie,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (o.valor.isEmpty ? actual == null : o.valor == actual) ? color : AppColores.borde,
                    width: (o.valor.isEmpty ? actual == null : o.valor == actual) ? 1.6 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.texto, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColores.primario)),
                    Text(o.dato, style: const TextStyle(fontSize: 11, color: AppColores.textoSecundario)),
                    if (o.pie.isNotEmpty)
                      Text(o.pie, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
                  ],
                ),
              ),
            ),
      ]),
      if (elegida != null) ...[
        const SizedBox(height: 6),
        Text(elegida.ayuda, style: const TextStyle(fontSize: 12, color: AppColores.textoSecundario)),
      ],
    ];
  }

  /// Esfuerzo del bloque: se aplica a todos sus ejercicios.
  Widget _rpeBloque(DiaAdmin b) => SizedBox(
    width: double.infinity,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _etiqueta('Esfuerzo (RPE)'),
        DropdownButtonFormField<int?>(
          key: ValueKey('${identityHashCode(b)}-rpeb-$_version'),
          initialValue: b.ejercicios.firstOrNull?.rpe,
          isExpanded: true,
          decoration: _decoracion(),
          hint: const Text('—'),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('—')),
            for (final banda in Rpe.bandas)
              for (var v = banda.desde; v <= banda.hasta; v++)
                DropdownMenuItem<int?>(value: v, child: Text('$v · ${banda.texto}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => b.aplicarRpe(v)),
        ),
      ],
    ),
  );

  List<Widget> _resumenYAvisos(String resumen, String? nota, List<String> avisos) => [
    const SizedBox(height: 10),
    Text(resumen, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColores.primario)),
    if (nota != null) ...[
      const SizedBox(height: 4),
      Text(nota, style: const TextStyle(fontSize: 11.5, color: AppColores.textoSecundario)),
    ],
    for (final a in avisos)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 15, color: AppColores.advertencia),
            const SizedBox(width: 5),
            Expanded(child: Text(a, style: const TextStyle(fontSize: 12))),
          ],
        ),
      ),
  ];

  static const _coloresEmom = [
    Color(0xFF7C3AED), Color(0xFF0369A1), Color(0xFF0F766E), Color(0xFFEA580C),
    Color(0xFFBE123C), Color(0xFF4F46E5), Color(0xFF65A30D), Color(0xFFB45309),
  ];

  Widget _panelEmom(DiaAdmin b, bool ultimo) {
    final intervalos = b.intervalosEmom;
    final ejs = b.ejercicios.where((e) => e.nombre.trim().isNotEmpty).toList();
    final filas = ejs.isNotEmpty ? ejs : b.ejercicios;
    final n = filas.length;
    final parejo = b.tiempoParejoEmom;
    return _panel(b, [
      ..._opciones(
        b,
        'Protocolo',
        [
          for (final p in Emom.protocolos)
            (valor: p.valor, texto: p.texto, dato: 'cada ${p.intervalo} s · ${p.minutos} min',
              pie: nivelesRutina[p.nivel] ?? '', ayuda: p.ayuda),
        ],
        b.protocoloEmom,
        (v) => b.aplicarProtocoloEmom(Emom.protocolos.firstWhere((p) => p.valor == v)),
      ),
      const SizedBox(height: 10),
      _grilla(columnas: 3, [
        _numero(b, 'int', 'Intervalo', b.intervaloSeg, (v) => b.intervaloSeg = _ent(v), sufijo: 's'),
        _numero(b, 'tl', 'Tiempo total', b.tiempoLimiteSeg == null ? null : b.tiempoLimiteSeg! ~/ 60,
            (v) => b.tiempoLimiteSeg = _ent(v) == null ? null : _ent(v)! * 60, sufijo: 'min'),
        if (!ultimo)
          _numero(b, 'db', 'Descanso al terminar', b.descansoBloqueSeg, (v) => b.descansoBloqueSeg = _ent(v),
              sufijo: 's'),
      ]),
      const SizedBox(height: 10),
      _rpeBloque(b),
      ..._resumenYAvisos(
        '$intervalos intervalos de ${b.intervaloEmom} s · ${formatoDuracion(intervalos * b.intervaloEmom)}'
        '${n > 0 ? ' · cada ejercicio ${intervalos ~/ n} veces' : ''}',
        'Al inicio de cada intervalo se hace la tarea; lo que sobra es el descanso.',
        b.avisosEmom,
      ),
      if (n > 0 && intervalos > 0) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (var k = 0; k < (intervalos > 30 ? 30 : intervalos); k++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _coloresEmom[(k % n) % _coloresEmom.length].withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${k + 1} ${String.fromCharCode(65 + (k % n) % 26)}',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _coloresEmom[(k % n) % _coloresEmom.length]),
                ),
              ),
          ],
        ),
      ],
      if (parejo != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() {
              b.tiempoLimiteSeg = parejo;
              _version++;
            }),
            child: Text('Usar ${formatoDuracion(parejo)} para que todos se repitan igual'),
          ),
        ),
    ]);
  }

  Widget _estimacionEmom(DiaAdmin b, EjercicioAdmin e) {
    final est = b.estimacionEmom(e);
    final (fondo, texto) = switch (est.estado) {
      'sin_descanso' => (AppColores.error, AppColores.error),
      'ok' => (AppColores.exito, AppColores.exito),
      _ => (AppColores.advertencia, AppColores.advertencia),
    };
    final mensaje = est.estado == 'sin_dato'
        ? 'Indica repeticiones o tiempo para estimar el descanso'
        : '≈ ${est.trabajo} s de trabajo · ${est.descanso} s de descanso'
              '${est.estado == 'sin_descanso' ? ' · casi sin descanso' : est.estado == 'corto' ? ' · muy corto' : ''}';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(color: fondo.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Expanded(child: Text(mensaje, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: texto))),
          if (est.estado != 'ok' && est.estado != 'sin_dato' && e.repeticiones > 0)
            TextButton(
              onPressed: () => setState(() {
                e.repeticiones = b.repsSugeridasEmom(e);
                _version++;
              }),
              child: Text('Usar ${b.repsSugeridasEmom(e)} reps'),
            ),
        ],
      ),
    );
  }

  Widget _panelAmrap(DiaAdmin b, bool ultimo) {
    final ronda = b.rondaAmrap;
    return _panel(b, [
      ..._opciones(
        b,
        'Protocolo',
        [
          for (final p in Amrap.protocolos)
            (valor: p.valor, texto: p.texto, dato: formatoDuracion(p.segundos), pie: nivelesRutina[p.nivel] ?? '',
              ayuda: p.ayuda),
        ],
        b.protocoloAmrap,
        (v) => b.aplicarProtocoloAmrap(Amrap.protocolos.firstWhere((p) => p.valor == v)),
      ),
      const SizedBox(height: 10),
      _grilla(columnas: 2, [
        _numero(b, 'tl', 'Tiempo límite', b.tiempoLimiteSeg == null ? null : b.tiempoLimiteSeg! ~/ 60,
            (v) => b.tiempoLimiteSeg = _ent(v) == null ? null : _ent(v)! * 60, sufijo: 'min'),
        if (!ultimo)
          _numero(b, 'db', 'Descanso al terminar', b.descansoBloqueSeg, (v) => b.descansoBloqueSeg = _ent(v),
              sufijo: 's'),
      ]),
      const SizedBox(height: 10),
      _rpeBloque(b),
      ..._resumenYAvisos(
        '${formatoDuracion(b.tiempoLimiteSeg ?? 0)} de tiempo límite'
        '${ronda > 0 ? ' · una ronda ≈ ${formatoDuracion(ronda)} · ≈ ${b.rondasAmrap} rondas' : ''}',
        'Se repite la secuencia todas las veces posibles. El resultado se anota como rondas completas más las '
            'repeticiones de la ronda incompleta.',
        b.avisosAmrap,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => _repetirBloque(b),
          icon: const Icon(Icons.repeat_rounded, size: 18),
          label: const Text('Repetir el bloque (series)'),
        ),
      ),
    ]);
  }

  Widget _panelMovilidad(DiaAdmin b, bool ultimo) {
    final ejs = b.ejercicios.where((e) => e.nombre.trim().isNotEmpty).toList();
    final porLado = ejs.where((e) => e.porLado).length;
    return _panel(b, [
      ..._opciones(
        b,
        'Modo',
        [
          for (final m in Movilidad.modos)
            (valor: m.valor, texto: m.texto, dato: m.trabajo != null ? 'sostener ${m.trabajo} s' : '${m.reps} por lado',
              pie: m.cuando, ayuda: m.ayuda),
        ],
        b.modoMovilidad,
        (v) => b.aplicarModoMovilidad(Movilidad.modo(v)!),
      ),
      const SizedBox(height: 10),
      _grilla(columnas: 3, [
        _numero(b, 'rondas', 'Vueltas', b.rondas, (v) => b.rondas = _ent(v) ?? 1),
        _numero(b, 'dr', 'Descanso entre vueltas', b.descansoRondaSeg, (v) => b.descansoRondaSeg = _ent(v),
            sufijo: 's'),
        if (!ultimo)
          _numero(b, 'db', 'Descanso al terminar', b.descansoBloqueSeg, (v) => b.descansoBloqueSeg = _ent(v),
              sufijo: 's'),
      ]),
      const SizedBox(height: 10),
      _rpeBloque(b),
      ..._resumenYAvisos(
        '${ejs.length} ejercicios · ${b.rondas} ${b.rondas == 1 ? 'vuelta' : 'vueltas'}'
        '${porLado > 0 ? ' · $porLado por lado (cuentan doble)' : ''}'
        ' · ${formatoDuracion(MotorRutina.duracionBloque(b.plan))}',
        null,
        b.avisosMovilidad(_bloquesDelDia),
      ),
    ]);
  }

  /// Reglas del bloque HIIT: protocolo, intervalo único, intensidad,
  /// recuperación, resumen y avisos. Igual que PanelHiit.vue del web.
  Widget _panelHiit(DiaAdmin b, bool ultimo) {
    final i = b.intervaloHiit;
    final protocolo = Hiit.protocolo(b.protocoloHiit);
    final intervalos = b.intervalosHiit;
    final delDia = _bloquesDelDia;
    final avisos = b.avisosHiit(delDia, _rutina.nivel);
    final vueltas = protocolo == null || intervalos == protocolo.intervalos ? null : b.vueltasPara(protocolo.intervalos);
    final color = b.metodologia.color;
    Widget chip(String titulo, String dato, bool activo, VoidCallback onTap, {String? nivel}) => GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
        decoration: BoxDecoration(
          color: AppColores.superficie,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: activo ? color : AppColores.borde, width: activo ? 1.6 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColores.primario)),
            Text(dato, style: const TextStyle(fontSize: 11, color: AppColores.textoSecundario)),
            if (nivel != null)
              Text(nivelesRutina[nivel] ?? nivel,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _etiqueta('Protocolo'),
          _dosColumnas([
              for (final p in Hiit.protocolos)
                chip(p.texto, '${p.trabajo}/${p.recuperacion} s · ${p.intervalos}×', protocolo?.valor == p.valor,
                    () => setState(() {
                          b.aplicarProtocolo(p);
                          _version++;
                        }),
                    nivel: p.nivel),
              chip('Personalizado', 'tus tiempos', protocolo == null, () {}),
          ]),
          if (protocolo != null) ...[
            const SizedBox(height: 6),
            Text(protocolo.ayuda, style: const TextStyle(fontSize: 12, color: AppColores.textoSecundario)),
          ],
          const SizedBox(height: 10),
          _grilla(columnas: 3, [
            _numero(b, 'ht', 'Trabajo', i.trabajo, (v) => b.aplicarIntervalo(_ent(v), b.intervaloHiit.recuperacion),
                sufijo: 's'),
            _numero(b, 'hr', 'Recuperación', i.recuperacion, (v) => b.aplicarIntervalo(b.intervaloHiit.trabajo, _ent(v)),
                sufijo: 's'),
            _numero(b, 'rondas', 'Vueltas', b.rondas, (v) => b.rondas = _ent(v) ?? 1),
            if (!ultimo)
              _numero(b, 'db', 'Descanso al terminar', b.descansoBloqueSeg, (v) => b.descansoBloqueSeg = _ent(v),
                  sufijo: 's'),
          ]),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _etiqueta('Tipo de recuperación'),
                    Row(
                      children: [
                        for (final r in Hiit.recuperaciones.entries) ...[
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => b.recuperacion = b.recuperacion == r.key ? null : r.key),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: b.recuperacion == r.key ? AppColores.superficie : AppColores.fondo,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: b.recuperacion == r.key ? AppColores.primario : Colors.transparent),
                                ),
                                child: Text(r.value,
                                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColores.primario, fontSize: 13)),
                              ),
                            ),
                          ),
                          if (r.key == 'ACTIVA') const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _etiqueta('Esfuerzo (RPE)'),
                    DropdownButtonFormField<int?>(
                      key: ValueKey('${identityHashCode(b)}-hrpe-$_version'),
                      initialValue: i.rpe,
                      isExpanded: true,
                      decoration: _decoracion(),
                      hint: const Text('—'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('—')),
                        for (final banda in Rpe.bandas)
                          for (var v = banda.desde; v <= banda.hasta; v++)
                            DropdownMenuItem<int?>(
                              value: v,
                              child: Text('$v · ${banda.texto}', overflow: TextOverflow.ellipsis),
                            ),
                      ],
                      onChanged: (v) => setState(() => b.aplicarRpe(v)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (b.recuperacion != null) ...[
            const SizedBox(height: 4),
            Text(Hiit.ayudaRecuperacion[b.recuperacion] ?? '',
                style: const TextStyle(fontSize: 11.5, color: AppColores.textoSecundario)),
          ],
          const SizedBox(height: 10),
          Text(
            '$intervalos intervalos · ${i.trabajo} s / ${i.recuperacion} s · relación ${Hiit.relacion(i.trabajo, i.recuperacion)}'
            ' · ${formatoDuracion(b.trabajoDuroHiit)} de trabajo duro',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColores.primario),
          ),
          if (intervalos > 0) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 10,
              child: Row(
                children: [
                  for (var k = 0; k < (intervalos > 16 ? 16 : intervalos); k++) ...[
                    Expanded(
                      flex: i.trabajo > 0 ? i.trabajo : 1,
                      child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                    ),
                    if (i.recuperacion > 0 && k < intervalos - 1)
                      Expanded(
                        flex: i.recuperacion,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(color: AppColores.borde, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
          if (vueltas != null && vueltas != b.rondas)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() {
                  b.rondas = vueltas;
                  _version++;
                }),
                child: Text('${protocolo!.texto} son ${protocolo.intervalos} intervalos: usar $vueltas vueltas'),
              ),
            ),
          if (!b.tieneCalentamiento(delDia)) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              decoration: BoxDecoration(
                color: AppColores.advertencia.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Un HIIT siempre va con calentamiento antes y vuelta a la calma después.',
                        style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(onPressed: () => _agregarPreparacion(b), child: const Text('Agregarlos')),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _repetirBloque(b),
              icon: const Icon(Icons.repeat_rounded, size: 18),
              label: const Text('Repetir el bloque (series)'),
            ),
          ),
          for (final a in avisos)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 15, color: AppColores.advertencia),
                  const SizedBox(width: 5),
                  Expanded(child: Text(a, style: const TextStyle(fontSize: 12))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Trabajo y descanso iguales para todos los ejercicios del bloque.
  Widget _aplicarATodosBarra(DiaAdmin b) {
    final (trabajo, descanso) = _rapido[b] ?? (30, 15);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: AppColores.fondo,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Mismo tiempo para todos los ejercicios',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          _grilla(columnas: 2, [
            _numero(b, 'rt', 'Trabajo', trabajo, (v) => _rapido[b] = (_ent(v) ?? 0, descanso), sufijo: 's'),
            if (b.metodologia.usa(CampoMetodologia.descanso))
              _numero(b, 'rd', 'Descanso', descanso, (v) => _rapido[b] = (trabajo, _ent(v) ?? 0), sufijo: 's'),
          ]),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _aplicarATodos(b),
            icon: const Icon(Icons.flash_on_rounded, size: 16),
            label: const Text('Aplicar a todos'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- Ejercicio
  /// Ejercicios con los detalles a la vista (tempo, velocidad, lado, RPE, notas).
  final _detallesAbiertos = Set<EjercicioAdmin>.identity();

  /// "Tempo 2-1 · Lento · RPE 6": lo que ya tienen los detalles plegados.
  String _resumenDetalles(DiaAdmin b, EjercicioAdmin e) {
    final m = b.metodologia;
    final partes = <String>[
      if (!b.esHiit && m.usa(CampoMetodologia.repeticiones) && !m.sinRitmo &&
          ((e.tempoBajadaSeg ?? 0) > 0 || (e.tempoSubidaSeg ?? 0) > 0))
        'Tempo ${e.tempoBajadaSeg ?? 0}-${e.tempoSubidaSeg ?? 0}',
      if (!b.esHiit && !m.sinRitmo && e.velocidad != null) Velocidad.texto(e.velocidad),
      if (!b.esHiit && e.porLado) 'Por lado',
      if (!b.esHiit && e.rpe != null) 'RPE ${e.rpe}',
      if ((e.observaciones ?? '').isNotEmpty) 'Con nota',
    ];
    if (partes.isNotEmpty) return partes.join(' · ');
    return b.esHiit ? 'Agregar una nota' : 'Más detalles: tempo, esfuerzo, notas';
  }

  Widget _filaEjercicio(DiaAdmin b, int k) {
    final m = b.metodologia;
    final e = b.ejercicios[k];
    final grupo = _grupoDe(e);
    final ultimoDelCircuito = !m.esSeries && k == b.ejercicios.length - 1 && (b.descansoRondaSeg ?? 0) > 0;
    final abierto = _detallesAbiertos.contains(e);
    final vacio = e.nombre.trim().isEmpty;

    final principales = <Widget>[
      if (!b.esHiit) ...[
        if (m.usa(CampoMetodologia.series))
          _numero(e, 'series', 'Series', e.series, (v) => e.series = _ent(v) ?? 0),
        if (m.usa(CampoMetodologia.trabajo))
          _numero(e, 'trabajo', m.etiquetaTrabajo, e.trabajoSeg, (v) => e.trabajoSeg = _ent(v), sufijo: 's'),
        if (m.usa(CampoMetodologia.repeticiones))
          _numero(e, 'reps', 'Reps', e.repeticiones, (v) => e.repeticiones = _ent(v) ?? 0),
        if (m.usa(CampoMetodologia.peso))
          _numero(e, 'peso', 'Peso', e.pesoKg, (v) {
            final p = double.tryParse(v);
            e.pesoKg = p == null || p <= 0 ? null : p;
          }, sufijo: 'kg', decimal: true),
        if (m.usa(CampoMetodologia.descanso))
          Opacity(
            opacity: ultimoDelCircuito ? 0.45 : 1,
            child: _numero(
              e,
              'descanso',
              // La unidad ya va como sufijo: "Descanso entre series (s)" -> "Descanso".
              m.etiquetaDescanso.replaceAll(RegExp(r'\s*\(s(eg)?\)'), '').replaceAll(' entre series', ''),
              e.descansoSeg,
              (v) => e.descansoSeg = _ent(v),
              sufijo: 's',
            ),
          ),
      ],
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 2, 8),
      decoration: BoxDecoration(
        color: AppColores.fondo.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: vacio ? m.color.withValues(alpha: 0.5) : AppColores.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Qué ejercicio es: se toca para buscarlo o cambiarlo.
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _elegirEjercicio(b, e),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _miniatura(e.imagenUrl),
                            Positioned(
                              left: -5,
                              top: -5,
                              child: Container(
                                width: 20,
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: m.color, shape: BoxShape.circle),
                                child: Text(
                                  '${k + 1}',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                vacio ? 'Elegir ${m.etiquetaEjercicio.toLowerCase()}' : e.nombre,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                  color: vacio ? m.color : AppColores.textoPrincipal,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                vacio
                                    ? 'Toca para buscarlo'
                                    : '${grupo ?? 'Sin grupo'} · toca para cambiar',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColores.textoSecundario),
                              ),
                            ],
                          ),
                        ),
                        Icon(vacio ? Icons.search_rounded : Icons.swap_horiz_rounded,
                            size: 18, color: AppColores.textoSecundario),
                      ],
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 20, color: AppColores.textoSecundario),
                onSelected: (v) => setState(() {
                  switch (v) {
                    case 'subir':
                      b.ejercicios.insert(k - 1, b.ejercicios.removeAt(k));
                    case 'bajar':
                      b.ejercicios.insert(k + 1, b.ejercicios.removeAt(k));
                    case 'duplicar':
                      b.ejercicios.insert(k + 1, e.copia());
                    case 'quitar':
                      b.ejercicios.removeAt(k);
                  }
                }),
                itemBuilder: (_) => [
                  if (k > 0) const PopupMenuItem(value: 'subir', child: Text('Subir')),
                  if (k < b.ejercicios.length - 1) const PopupMenuItem(value: 'bajar', child: Text('Bajar')),
                  const PopupMenuItem(value: 'duplicar', child: Text('Duplicar')),
                  const PopupMenuItem(value: 'quitar', child: Text('Quitar', style: TextStyle(color: AppColores.error))),
                ],
              ),
            ],
          ),
          if (principales.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _grilla(principales, columnas: 4),
            ),
          ],
          // EMOM: cuánto ocupa la tarea del intervalo y cuánto descanso deja.
          if (b.tipo == 'EMOM' && !vacio) ...[
            const SizedBox(height: 8),
            Padding(padding: const EdgeInsets.only(right: 8), child: _estimacionEmom(b, e)),
          ],
          const SizedBox(height: 4),
          InkWell(
            onTap: () => setState(() => abierto ? _detallesAbiertos.remove(e) : _detallesAbiertos.add(e)),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 8, 4),
              child: Row(
                children: [
                  const Icon(Icons.tune_rounded, size: 16, color: AppColores.textoSecundario),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      abierto ? 'Ocultar detalles' : _resumenDetalles(b, e),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColores.primario),
                    ),
                  ),
                  Icon(
                    abierto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20,
                    color: AppColores.textoSecundario,
                  ),
                ],
              ),
            ),
          ),
          if (abierto)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 8, 2),
              child: _detallesEjercicio(b, e),
            ),
        ],
      ),
    );
  }

  /// Lo que se ajusta menos: tempo, por lado, velocidad, esfuerzo y notas.
  Widget _detallesEjercicio(DiaAdmin b, EjercicioAdmin e) {
    final m = b.metodologia;
    final conTempo = m.usa(CampoMetodologia.repeticiones) && !m.sinRitmo;
    // Con cada lado (30 s por lado, 10 zancadas por lado): cuenta doble.
    final porLado = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _etiqueta('Por lado', lineas: 2),
        GestureDetector(
          onTap: () => setState(() => e.porLado = !e.porLado),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: e.porLado ? m.color : AppColores.fondo,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              e.porLado ? 'Sí' : 'No',
              style: TextStyle(fontWeight: FontWeight.w700, color: e.porLado ? Colors.white : AppColores.textoSecundario),
            ),
          ),
        ),
      ],
    );
    final velocidad = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _etiqueta('Velocidad', lineas: 2),
        DropdownButtonFormField<String?>(
          key: ValueKey('${identityHashCode(e)}-vel-$_version'),
          initialValue: e.velocidad,
          isExpanded: true,
          decoration: _decoracion(),
          hint: const Text('—'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('—')),
            for (final v in Velocidad.valores)
              DropdownMenuItem<String?>(value: v, child: Text(Velocidad.texto(v), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => e.velocidad = v),
        ),
      ],
    );
    // Esfuerzo objetivo: escala de Borg del 1 al 10.
    final rpe = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _etiqueta('Esfuerzo (RPE)', lineas: 2),
        DropdownButtonFormField<int?>(
          key: ValueKey('${identityHashCode(e)}-rpe-$_version'),
          initialValue: e.rpe,
          isExpanded: true,
          decoration: _decoracion(),
          hint: const Text('—'),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('—')),
            for (final banda in Rpe.bandas)
              for (var v = banda.desde; v <= banda.hasta; v++)
                DropdownMenuItem<int?>(
                  value: v,
                  child: Text('$v · ${banda.texto}', overflow: TextOverflow.ellipsis),
                ),
          ],
          onChanged: (v) => setState(() => e.rpe = v),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!b.esHiit) ...[
          _grilla(columnas: 3, [
            if (conTempo) ...[
              _numero(e, 'baja', 'Tempo bajada', e.tempoBajadaSeg, (v) => e.tempoBajadaSeg = _ent(v), sufijo: 's'),
              _numero(e, 'sube', 'Tempo subida', e.tempoSubidaSeg, (v) => e.tempoSubidaSeg = _ent(v), sufijo: 's'),
            ],
            porLado,
          ]),
          const SizedBox(height: 10),
          if (!m.sinRitmo) ...[
            velocidad,
            const SizedBox(height: 10),
          ],
          rpe,
          const SizedBox(height: 10),
        ],
        _etiqueta('Observaciones'),
        TextFormField(
          key: ValueKey('${identityHashCode(e)}-obs'),
          initialValue: e.observaciones ?? '',
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 3,
          decoration: _decoracion(hint: 'Opcional: técnica, variantes…'),
          onChanged: (v) {
            e.observaciones = v.trim().isEmpty ? null : v.trim();
          },
        ),
      ],
    );
  }

  Widget _miniatura(String? url) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppColores.primario.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? Icon(Icons.fitness_center_rounded, size: 18, color: AppColores.primario.withValues(alpha: 0.5))
          : imagenRed(
              url,
              fit: BoxFit.cover,
              cacheWidth: 132,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.fitness_center_rounded, size: 18, color: AppColores.primario.withValues(alpha: 0.5)),
            ),
    );
  }

  // ------------------------------------------------------- Agregar bloque
  /// Un tipo por fila: nombre completo y su explicación corta.
  Widget _tipos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in Metodologia.todas) ...[
          InkWell(
            onTap: () => _agregarBloque(t.valor),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 6, 9),
              decoration: BoxDecoration(
                color: AppColores.superficie,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColores.borde),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: t.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(t.icono, size: 18, color: t.color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.texto,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColores.primario),
                        ),
                        Text(
                          t.ayuda,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColores.textoSecundario),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.add_circle_outline_rounded, color: t.color),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

/// Lo que se elige en la hoja de ejercicios.
class _Elegido {
  final String nombre;
  final EjercicioCatalogo? catalogo;
  final String? grupo;
  final bool crearNuevo;

  const _Elegido(this.nombre, {this.catalogo, this.grupo, this.crearNuevo = false});
}

/// Hoja para elegir un ejercicio: primero el grupo muscular (así nunca se
/// lista el catálogo entero) y luego el ejercicio; o se escribe a mano.
class _HojaElegirEjercicio extends StatefulWidget {
  final List<EjercicioCatalogo> catalogo;
  final List<String> grupos;
  final String? grupo;
  final String inicial;

  const _HojaElegirEjercicio({
    required this.catalogo,
    required this.grupos,
    this.grupo,
    required this.inicial,
  });

  @override
  State<_HojaElegirEjercicio> createState() => _HojaElegirEjercicioState();
}

class _HojaElegirEjercicioState extends State<_HojaElegirEjercicio> {
  late final _ctrl = TextEditingController(text: widget.inicial);
  late String? _grupo = widget.grupo;

  static String _norm(String t) => _FormRutinaAdminScreenState._normalizar(t);

  /// "Pecho · Principiante · Aislado"
  static String _detalle(EjercicioCatalogo e) => [
    e.grupoMuscular,
    nivelesRutina[e.nivel],
    tiposEjercicio[e.tipo],
  ].whereType<String>().join(' · ');

  int _cantidad(String g) => widget.catalogo.where((x) => _norm(x.grupoMuscular ?? '') == _norm(g)).length;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// Resultados que se muestran por página.
  static const _porPagina = 30;
  int _pagina = 1;

  void _elegirGrupo(String? g) => setState(() {
    _grupo = g;
    _pagina = 1;
  });

  @override
  Widget build(BuildContext context) {
    final q = _ctrl.text.trim().toLowerCase();
    // Sin grupo ni búsqueda se muestran los grupos, no el catálogo entero.
    final verGrupos = _grupo == null && q.isEmpty && widget.grupos.isNotEmpty;
    final delGrupo = _grupo == null
        ? widget.catalogo
        : widget.catalogo.where((x) => _norm(x.grupoMuscular ?? '') == _norm(_grupo!)).toList();
    // Primero los que empiezan por lo escrito y después los que lo contienen.
    final lista = verGrupos
        ? <EjercicioCatalogo>[]
        : q.isEmpty
        ? delGrupo
        : [
            ...delGrupo.where((e) => e.nombre.toLowerCase().startsWith(q)),
            ...delGrupo.where((e) => !e.nombre.toLowerCase().startsWith(q) && e.nombre.toLowerCase().contains(q)),
          ];
    final visibles = lista.take(_pagina * _porPagina).toList();
    final restantes = lista.length - visibles.length;
    final exacto = widget.catalogo.any((e) => e.nombre.toLowerCase() == q);
    final cabecera = <Widget>[
      if (q.isNotEmpty && !exacto)
        ListTile(
          leading: const Icon(Icons.edit_rounded),
          title: Text('Usar "${_ctrl.text.trim()}"'),
          subtitle: const Text('Sin imágenes del catálogo'),
          onTap: () => Navigator.pop(context, _Elegido(_ctrl.text.trim(), grupo: _grupo)),
        ),
      ListTile(
        leading: Icon(Icons.add_a_photo_outlined, color: AppColores.primario),
        title: Text(
          'Crear ejercicio con fotos',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColores.primario),
        ),
        onTap: () => Navigator.pop(context, _Elegido('', grupo: _grupo, crearNuevo: true)),
      ),
      const Divider(height: 1),
      if (verGrupos)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'ELIGE EL GRUPO MUSCULAR',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: AppColores.textoSecundario,
            ),
          ),
        ),
    ];
    final filas = verGrupos ? widget.grupos.length : visibles.length + 1;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'Elegir ejercicio',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColores.textoPrincipal),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _ctrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: AppColores.fondo,
                    hintText: _grupo == null ? 'Buscar o escribir el nombre' : 'Buscar en $_grupo',
                    prefixIcon: const Icon(Icons.search_rounded),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => setState(() => _pagina = 1),
                ),
              ),
              // Grupo elegido: se cambia sin salir de la hoja.
              if (!verGrupos && widget.grupos.isNotEmpty)
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    children: [
                      // El grupo elegido va primero para que siempre se vea.
                      for (final g in [
                        if (_grupo != null) _grupo,
                        null,
                        ...widget.grupos.where((x) => x != _grupo),
                      ]) ...[
                        ChoiceChip(
                          label: Text(g ?? 'Todos'),
                          selected: _grupo == g,
                          onSelected: (_) => _elegirGrupo(g),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView.builder(
                  itemCount: cabecera.length + filas,
                  itemBuilder: (context, k) {
                    if (k < cabecera.length) return cabecera[k];
                    final n = k - cabecera.length;
                    if (verGrupos) {
                      final g = widget.grupos[n];
                      return ListTile(
                        leading: const Icon(Icons.accessibility_new_rounded),
                        title: Text(g, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: Text(
                          '${_cantidad(g)}',
                          style: const TextStyle(color: AppColores.textoSecundario),
                        ),
                        onTap: () => _elegirGrupo(g),
                      );
                    }
                    if (n == visibles.length) {
                      if (lista.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('Sin coincidencias en el catálogo', style: TextStyle(color: AppColores.textoSecundario)),
                          ),
                        );
                      }
                      if (restantes <= 0) return const SizedBox(height: 16);
                      return TextButton.icon(
                        onPressed: () => setState(() => _pagina++),
                        icon: const Icon(Icons.expand_more_rounded),
                        label: Text('Ver ${restantes < _porPagina ? restantes : _porPagina} más · quedan $restantes'),
                      );
                    }
                    final e = visibles[n];
                    return ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: e.imagenUrl == null
                              ? Container(
                                  color: AppColores.fondo,
                                  child: const Icon(Icons.fitness_center_rounded, size: 18),
                                )
                              : imagenRed(
                                  e.imagenUrl!,
                                  fit: BoxFit.cover,
                                  cacheWidth: 132,
                                  errorBuilder: (_, _, _) => const Icon(Icons.fitness_center_rounded, size: 18),
                                ),
                        ),
                      ),
                      title: Text(e.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: _detalle(e).isEmpty ? null : Text(_detalle(e)),
                      onTap: () {
                        // El grupo de la fila: el del ejercicio, como figura en la lista de grupos.
                        final g = widget.grupos
                                .where((x) => _norm(x) == _norm(e.grupoMuscular ?? ''))
                                .firstOrNull ??
                            _grupo;
                        Navigator.pop(context, _Elegido(e.nombre, catalogo: e, grupo: g));
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
