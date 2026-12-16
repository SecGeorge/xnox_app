import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/features/caja/presentacion/caja_cerrada.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/autoregistro/dominio/registro_pendiente.dart';
import 'package:xnox_app/features/miembros/datos/repositorio_registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/validaciones_registro.dart';
import 'package:xnox_app/features/miembros/presentacion/screen/nuevo_miembro_screen.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/piezas_asistente.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/piezas_registro.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/registrar_biometrico.dart';
import 'package:xnox_app/features/pago_yape/presentacion/widget/tarjeta_qr_yape.dart';
import 'package:xnox_app/features/ventas/dominio/entidades/tipo_pago.dart';

/// Cobro de la membresía de un socio recién registrado. Replica "Realizar
/// pago" del panel web (RealizarPago.vue): plan, tipo de pago y N° de
/// operación, grupo fijo de disciplina, acompañantes 2x1, comprobante,
/// asesor de la venta, montos/deuda, matrícula y fechas, con las mismas
/// validaciones y el mismo payload a contratos.php.
///
/// Sirve para el alta, para renovar a un socio vencido y, con [modoFuturo],
/// para "Registrar contrato futuro": un contrato que arranca cuando termina
/// el actual ([fechaFinActual]).
///
/// Tras el cobro ofrece registrar la huella o el rostro en el biométrico.
/// Al cerrar devuelve `true`.
class CobrarMembresiaScreen extends StatefulWidget {
  final MiembroRegistrado miembro;
  final bool modoFuturo;
  final String? fechaFinActual;
  final String titulo;

  /// Cobro de un autorregistro: llega con el plan, la fecha, el medio y el N°
  /// de operación que eligió el cliente, y al cobrar el registro pasa a
  /// aprobado en la misma transacción (contratos.php recibe autoregistro_id).
  final CobroAutoregistro? autoregistro;

  /// Para pruebas; por defecto el del servidor.
  final RepositorioRegistroMiembro? repo;

  const CobrarMembresiaScreen({
    super.key,
    required this.miembro,
    this.modoFuturo = false,
    this.fechaFinActual,
    this.titulo = 'Realizar pago',
    this.autoregistro,
    this.repo,
  });

  @override
  State<CobrarMembresiaScreen> createState() => _CobrarMembresiaScreenState();
}

class _CobrarMembresiaScreenState extends State<CobrarMembresiaScreen> {
  late final _repo = widget.repo ?? RepositorioRegistroMiembro();

  final _total = TextEditingController();
  final _inicial = TextEditingController();
  final _operacion = TextEditingController();
  final _montoMatricula = TextEditingController();
  final _pagoMatricula = TextEditingController();
  final _dni = TextEditingController();
  final _nombreBoleta = TextEditingController();
  final _ruc = TextEditingController();
  final _razonSocial = TextEditingController();
  final _direccionFactura = TextEditingController();
  final _motivo = TextEditingController();

  bool _cargando = true;
  bool _cobrando = false;
  Permisos _permisos = Permisos.desde('', 0);
  int? _usuarioId;

  List<MembresiaVenta> _membresias = const [];
  List<TipoPago> _tiposPago = const [];
  MembresiaVenta? _membresia;
  int? _tipoPagoId;

  // Plan de disciplina: grupos fijos que incluye y el elegido.
  List<GrupoClase>? _clasesSede;
  Map<int, EstadoGrupo> _estadosGrupo = const {};
  int? _grupoId;
  bool _cargandoGrupos = false;

  // Promoción 2x1: quiénes entran con este mismo pago.
  List<MiembroBusqueda?> _acompanantes = const [];

  InfoMatricula? _matricula;
  bool _cobrarMatricula = false;

  String _tipoComprobante = '03';
  bool _buscandoDoc = false;

  SugerenciaAsesor? _sugerencia;
  List<Asesor> _asesoresVenta = const [];
  int? _asesorElegido;

  String _fechaInicio = fechaIso(DateTime.now());
  String? _fechaLimite;

  // Resultado: panel final con el comprobante y el biométrico.
  ResultadoCobro? _resultado;
  List<PersonaBiometrico> _personasBiometrico = const [];

  MiembroRegistrado get _m => widget.miembro;

  String? get _finActual {
    final f = widget.fechaFinActual;
    return f == null || f.length < 10 ? null : f.substring(0, 10);
  }

  /// Día siguiente al fin de la membresía actual (o mañana si no se conoce).
  String get _fechaMinFutura {
    final base = DateTime.tryParse(_finActual ?? '') ?? DateTime.now();
    return fechaIso(DateTime(base.year, base.month, base.day + 1));
  }

  @override
  void initState() {
    super.initState();
    _nombreBoleta.text = _m.nombre;
    final dni = _m.codigo.replaceAll(RegExp(r'\D'), '');
    _dni.text = dni.length > 8 ? dni.substring(0, 8) : dni;
    // Se sugiere iniciar justo después de que termina el contrato vigente.
    if (widget.modoFuturo) _fechaInicio = _fechaMinFutura;
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [
      _total,
      _inicial,
      _operacion,
      _montoMatricula,
      _pagoMatricula,
      _dni,
      _nombreBoleta,
      _ruc,
      _razonSocial,
      _direccionFactura,
      _motivo,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    final permisos = await Permisos.cargar();
    final usuario = await _repo.usuarioId();
    final resultados = await Future.wait<Object?>([
      _repo.membresias().catchError((_) => <MembresiaVenta>[]),
      _repo.tiposPago().catchError((_) => <TipoPago>[]),
      _repo.matricula(_m.id).catchError((_) => null),
      _repo.sugerenciaAsesor(_m.id).catchError((_) => null),
      _repo.asesoresVenta().catchError((_) => <Asesor>[]),
    ]);
    if (!mounted) return;
    final matricula = resultados[2] as InfoMatricula?;
    final sugerencia = resultados[3] as SugerenciaAsesor?;
    setState(() {
      _permisos = permisos;
      _usuarioId = usuario;
      _membresias = resultados[0] as List<MembresiaVenta>;
      _tiposPago = resultados[1] as List<TipoPago>;
      _matricula = matricula;
      if (matricula != null) {
        _montoMatricula.text = matricula.montoSugerido.toStringAsFixed(2);
        _pagoMatricula.text = _montoMatricula.text;
        _cobrarMatricula = matricula.sugerir;
      }
      _sugerencia = sugerencia;
      _asesoresVenta = resultados[4] as List<Asesor>;
      _asesorElegido = sugerencia?.asesorCrm ?? usuario;
      _cargando = false;
    });
    _prellenarAutoregistro();
  }

  /// Lo que eligió el cliente en el formulario del QR.
  void _prellenarAutoregistro() {
    final ar = widget.autoregistro;
    if (ar == null) return;
    final plan = _membresias.where((m) => m.id == ar.membresiaId).firstOrNull;
    if (plan != null) _elegirMembresia(plan);
    setState(() {
      if (ar.fechaInicio.length >= 10) _fechaInicio = ar.fechaInicio.substring(0, 10);
      if (ar.tipoPagoId != null && _tiposPago.any((t) => t.id == ar.tipoPagoId)) {
        _tipoPagoId = ar.tipoPagoId;
      }
      if (ar.numeroOperacion != null) _operacion.text = ar.numeroOperacion!;
    });
  }

  // ----------------------------------------------------------- Derivados

  bool get _puedeEditarTotal => _permisos.esAdministrador || _permisos.enRol(PermisosEspeciales.editarMontoTotal);

  bool get _rolPideOperacion => _permisos.enRol(PermisosEspeciales.numeroOperacion);

  TipoPago? get _tipoPago => _tiposPago.where((t) => t.id == _tipoPagoId).firstOrNull;

  bool get _pideOperacion =>
      ValidacionesRegistro.requiereOperacion(rolPideOperacion: _rolPideOperacion, nombreTipoPago: _tipoPago?.nombre);

  double? get _montoTotal => leerMonto(_total.text);
  double get _montoInicial => leerMonto(_inicial.text) ?? 0;
  double get _deuda => ValidacionesRegistro.deuda(_montoTotal, _montoInicial);
  double get _montoMat => leerMonto(_montoMatricula.text) ?? 0;
  double get _pagoMat => leerMonto(_pagoMatricula.text) ?? 0;
  double get _restoMatricula => (_montoMat - _pagoMat) > 0 ? _montoMat - _pagoMat : 0;
  double get _totalHoy => _montoInicial + (_cobrarMatricula ? _pagoMat : 0);

  bool get _montoBajoMinimo {
    final minimo = _membresia?.precioMinimo;
    final total = _montoTotal;
    return minimo != null && total != null && total < minimo;
  }

  List<GrupoClase> get _gruposPlan {
    final plan = _membresia;
    if (plan == null || !plan.esDisciplina || _clasesSede == null) {
      return const [];
    }
    return _clasesSede!.where((c) => c.incluyePlan(plan.id)).toList();
  }

  bool get _puedeCambiarAsesor => _permisos.enRol(PermisosEspeciales.cambiarAsesorVenta);
  int? get _asesorCrm => _sugerencia?.asesorCrm;
  bool get _asesorBloqueado => _asesorCrm != null && _asesorCrm != _usuarioId && !_puedeCambiarAsesor;
  bool get _pideMotivo => _asesorCrm != null && (_asesorElegido ?? _usuarioId) != _asesorCrm;

  // -------------------------------------------------------------- Acciones

  void _elegirMembresia(MembresiaVenta m) {
    setState(() {
      _membresia = m;
      _grupoId = null;
      _estadosGrupo = const {};
      _acompanantes = List.generate(m.cuposAcompanantes, (i) => i < _acompanantes.length ? _acompanantes[i] : null);
      // Arranca con el precio de la membresía; se puede editar con permiso.
      _total.text = m.precio.toStringAsFixed(2);
      _inicial.text = _pagaCompleto ? _total.text : '';
      _fechaLimite = null;
    });
    _prepararGrupos(m);
  }

  Future<void> _prepararGrupos(MembresiaVenta plan) async {
    if (!plan.esDisciplina) return;
    setState(() => _cargandoGrupos = true);
    try {
      _clasesSede ??= await _repo.clasesSede().catchError((_) => <GrupoClase>[]);
      final grupos = _gruposPlan;
      final estados = <int, EstadoGrupo>{};
      await Future.wait(
        grupos.map((g) async {
          final e = await _repo
              .validarGrupo(claseId: g.id, miembroId: _m.id, fecha: _fechaInicio)
              .catchError((_) => null);
          if (e != null) estados[g.id] = e;
        }),
      );
      if (!mounted || _membresia != plan) return;
      // Renovación: se queda en su grupo. Si solo uno tiene cupo, va ese.
      final suyo = grupos.where((g) => estados[g.id]?.yaAlumno ?? false);
      final conCupo = grupos.where((g) => !(estados[g.id]?.lleno ?? false)).toList();
      setState(() {
        _estadosGrupo = estados;
        _grupoId = suyo.isNotEmpty ? suyo.first.id : (conCupo.length == 1 ? conCupo.first.id : null);
      });
    } finally {
      if (mounted) setState(() => _cargandoGrupos = false);
    }
  }

  void _alCambiarTotal(String _) {
    // Si paga todo, lo que paga ahora es el total.
    if (_pagaCompleto) _inicial.text = _total.text;
    _revisarDeuda();
  }

  void _cambiarPagaCompleto(bool completo) {
    setState(() {
      _pagaCompleto = completo;
      _inicial.text = completo ? _total.text : '';
      if (completo) _fechaLimite = null;
    });
  }

  void _alCambiarInicial(String _) {
    final total = _montoTotal ?? 0;
    if (_montoInicial > total) {
      _inicial.text = total.toStringAsFixed(2);
      _inicial.selection = TextSelection.collapsed(offset: _inicial.text.length);
    }
    _revisarDeuda();
  }

  void _revisarDeuda() {
    setState(() {
      if (_deuda <= 0) _fechaLimite = null;
    });
  }

  Future<void> _elegirFecha({required bool limite}) async {
    final inicio = DateTime.parse(_fechaInicio);
    final actual = DateTime.tryParse(limite ? (_fechaLimite ?? '') : _fechaInicio);
    final hoy = DateTime.now();
    final primera = limite ? inicio : (widget.modoFuturo ? DateTime.parse(_fechaMinFutura) : DateTime(hoy.year - 1));
    var inicial = actual ?? inicio;
    if (inicial.isBefore(primera)) inicial = primera;
    final f = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primera,
      lastDate: DateTime(hoy.year + 3),
      helpText: limite
          ? 'Fecha límite de pago'
          : (widget.modoFuturo ? 'Inicio del contrato futuro' : 'Inicio de membresía'),
    );
    if (f == null || !mounted) return;
    setState(() {
      if (limite) {
        _fechaLimite = fechaIso(f);
      } else {
        _fechaInicio = fechaIso(f);
        // La fecha límite no puede quedar antes del inicio.
        if (_fechaLimite != null && _fechaLimite!.compareTo(_fechaInicio) < 0) {
          _fechaLimite = null;
        }
      }
    });
  }

  Future<void> _buscarDni() async {
    final dni = _dni.text.trim();
    if (dni.length != 8) {
      await avisar(context, titulo: 'Alerta', mensaje: 'El DNI debe tener 8 dígitos');
      return;
    }
    setState(() => _buscandoDoc = true);
    final p = await _repo.buscarDni(dni).catchError((_) => null);
    if (!mounted) return;
    setState(() => _buscandoDoc = false);
    if (p == null) {
      await avisar(context, titulo: 'Alerta', mensaje: 'No se encontró el DNI');
      return;
    }
    setState(() => _nombreBoleta.text = p.nombreCompleto);
  }

  Future<void> _buscarRuc() async {
    final ruc = _ruc.text.trim();
    if (ruc.length != 11) {
      await avisar(context, titulo: 'Alerta', mensaje: 'El RUC debe tener 11 dígitos');
      return;
    }
    setState(() => _buscandoDoc = true);
    final e = await _repo.buscarRuc(ruc).catchError((_) => null);
    if (!mounted) return;
    setState(() => _buscandoDoc = false);
    if (e == null) {
      await avisar(context, titulo: 'Alerta', mensaje: 'No se encontró el RUC');
      return;
    }
    setState(() {
      _razonSocial.text = e.razonSocial;
      if (e.direccion.isNotEmpty) _direccionFactura.text = e.direccion;
    });
  }

  Future<void> _elegirAcompanante(int i) async {
    final elegido = await mostrarHojaModerna<MiembroBusqueda>(
      context,
      builder: (_) => _HojaAcompanante(repo: _repo, pagadorId: _m.id),
    );
    if (elegido == null || !mounted) return;
    if (elegido.id == _m.id) {
      await avisar(context, titulo: 'Alerta', mensaje: 'Ese DNI es de la misma persona que paga');
      return;
    }
    setState(() {
      _acompanantes = List.of(_acompanantes)..[i] = elegido;
    });
  }

  /// Caja con la que se cobra (`exigirCajaSesion` del web). `(false, _)` = no
  /// se puede cobrar; el id va en null si el rol cobra con la caja cerrada.
  Future<(bool, int?)> _resolverCaja() async {
    final abiertas = await _repo.cajasAbiertas().catchError((_) => <SesionCaja>[]);
    if (!mounted) return (false, null);
    if (abiertas.isEmpty) {
      if (_permisos.enRol(PermisosEspeciales.cobrarSinCaja)) {
        return (true, null);
      }
      final abrio = await avisarCajaCerrada(context, accion: 'registrar el pago');
      if (!abrio || !mounted) return (false, null);
      return _resolverCaja();
    }
    if (abiertas.length == 1) return (true, abiertas.first.id);
    final elegida = await showDialog<SesionCaja>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Elige la caja'),
        children: [
          for (final s in abiertas)
            SimpleDialogOption(onPressed: () => Navigator.of(ctx).pop(s), child: Text(s.etiqueta)),
        ],
      ),
    );
    return elegida == null ? (false, null) : (true, elegida.id);
  }

  Future<void> _cobrar() async {
    final membresia = _membresia;
    final total = _montoTotal;
    String? error = ValidacionesRegistro.pago(
      membresia: membresia,
      tipoPagoId: _tipoPagoId,
      errorOperacion: ValidacionesRegistro.numeroOperacion(
        rolPideOperacion: _rolPideOperacion,
        nombreTipoPago: _tipoPago?.nombre,
        numero: _operacion.text,
      ),
      montoTotal: total,
      montoInicial: _montoInicial,
      cobrarMatricula: _cobrarMatricula,
      montoMatricula: _montoMat,
      pagoMatricula: _pagoMat,
      fechaInicio: _fechaInicio,
      fechaLimitePago: _fechaLimite,
      modoFuturo: widget.modoFuturo,
      fechaFinActual: _finActual,
      hoy: fechaIso(DateTime.now()),
    );
    error ??= ValidacionesRegistro.acompanantes(_acompanantes.map((a) => a?.id).toList(), _m.id);
    final hayGrupos = _gruposPlan.isNotEmpty;
    error ??= ValidacionesRegistro.grupo(hayGrupos: hayGrupos, grupoId: _grupoId, estado: _estadosGrupo[_grupoId]);
    if (error != null) {
      await avisar(context, titulo: 'Alerta', mensaje: error);
      return;
    }

    setState(() => _cobrando = true);
    try {
      final (puede, cajaSesionId) = await _resolverCaja();
      if (!puede || !mounted) return;

      final comprobante = DatosComprobante()
        ..tipo = _tipoComprobante
        ..dni = _dni.text.trim()
        ..nombre = _nombreBoleta.text
        ..ruc = _ruc.text.trim()
        ..razonSocial = _razonSocial.text
        ..direccion = _direccionFactura.text;
      final errorComp = ValidacionesRegistro.comprobante(comprobante);
      if (errorComp != null) {
        await avisar(context, titulo: 'Alerta', mensaje: errorComp);
        return;
      }

      final asesor = _sugerencia == null
          ? const <String, dynamic>{}
          : ValidacionesRegistro.asesorVenta(
              usuarioId: _usuarioId,
              asesorCrm: _asesorCrm,
              elegido: _asesorElegido,
              puedeCambiar: _puedeCambiarAsesor,
              motivo: _motivo.text,
            );
      if (asesor == null) {
        await avisar(context, titulo: 'Alerta', mensaje: 'Escribe el motivo del cambio de asesor');
        return;
      }

      final deuda = _deuda;
      final r = await _repo.cobrar({
        'matricula': _m.matricula,
        'miembro_id': _m.id,
        'montoTotal': total,
        'idMembresia': membresia!.id,
        'duracion': membresia.duracion,
        // La membresía puede durar meses, días o ambos.
        'duracion_dias': membresia.duracionDias,
        'fechaInicio': _fechaInicio,
        'montoInicial': _montoInicial,
        'deuda': deuda,
        'tipoPago': _tipoPagoId,
        'numero_operacion': ValidacionesRegistro.numeroOperacionPayload(
          rolPideOperacion: _rolPideOperacion,
          nombreTipoPago: _tipoPago?.nombre,
          numero: _operacion.text,
        ),
        'caja_sesion_id': cajaSesionId,
        'comprobante': comprobante.aPayload(),
        'fechaLimitePago': deuda > 0 ? _fechaLimite : null,
        'monto_matricula': _cobrarMatricula ? _montoMat : 0,
        'pago_matricula': _cobrarMatricula ? _pagoMat : 0,
        'grupo_clase_id': hayGrupos ? _grupoId : null,
        'acompanantes': [for (final a in _acompanantes) a!.id],
        // Autorregistro que se aprueba con este cobro
        if (widget.autoregistro != null) 'autoregistro_id': widget.autoregistro!.autoregistroId,
        ...asesor,
      });
      if (!mounted) return;
      if (!r.exito) {
        await avisar(context, titulo: 'Alerta', mensaje: r.mensaje);
        return;
      }
      setState(() {
        _resultado = r;
        _personasBiometrico = [
          PersonaBiometrico(miembroId: _m.id, nombre: _m.nombre),
          for (final a in _acompanantes) PersonaBiometrico(miembroId: a!.id, nombre: a.nombre),
        ];
      });
    } finally {
      if (mounted) setState(() => _cobrando = false);
    }
  }

  // ----------------------------------------------------------------- Vista

  /// Paso del asistente: 0 plan, 1 pago, 2 comprobante.
  int _paso = 0;

  /// Paga todo ahora (lo normal) o solo una parte y queda debiendo.
  bool _pagaCompleto = true;

  /// El precio solo se toca si se pide (y con permiso).
  bool _editarPrecio = false;

  static const _pasos = ['Plan', 'Pago', 'Comprobante'];

  /// Lo que falta en el paso del plan; también confirma si no encaja en el grupo.
  Future<bool> _validarPlan() async {
    String? error = _membresia == null ? 'Elige un plan' : null;
    error ??= ValidacionesRegistro.acompanantes(_acompanantes.map((a) => a?.id).toList(), _m.id);
    final hayGrupos = _gruposPlan.isNotEmpty;
    error ??= ValidacionesRegistro.grupo(hayGrupos: hayGrupos, grupoId: _grupoId, estado: _estadosGrupo[_grupoId]);
    if (error != null) {
      await avisar(context, titulo: 'Falta algo', mensaje: error);
      return false;
    }
    // No encaja en el grupo (edad/género): recepción decide.
    final avisos = _estadosGrupo[_grupoId]?.avisos ?? const [];
    if (hayGrupos && avisos.isNotEmpty) {
      final seguir = await confirmarDialog(
        context,
        titulo: 'No encaja en el grupo',
        mensaje: '${avisos.map((a) => '• $a').join('\n')}\n\n¿Lo inscribes igual?',
        icono: Icons.warning_amber_rounded,
        textoConfirmar: 'Inscribir igual',
        textoCancelar: 'Cambiar',
      );
      if (!seguir) return false;
    }
    return true;
  }

  Future<bool> _validarPago() async {
    final error = ValidacionesRegistro.pago(
      membresia: _membresia,
      tipoPagoId: _tipoPagoId,
      errorOperacion: ValidacionesRegistro.numeroOperacion(
        rolPideOperacion: _rolPideOperacion,
        nombreTipoPago: _tipoPago?.nombre,
        numero: _operacion.text,
      ),
      montoTotal: _montoTotal,
      montoInicial: _montoInicial,
      cobrarMatricula: _cobrarMatricula,
      montoMatricula: _montoMat,
      pagoMatricula: _pagoMat,
      fechaInicio: _fechaInicio,
      fechaLimitePago: _fechaLimite,
      modoFuturo: widget.modoFuturo,
      fechaFinActual: _finActual,
      hoy: fechaIso(DateTime.now()),
    );
    if (error != null) {
      await avisar(context, titulo: 'Falta algo', mensaje: error);
      return false;
    }
    return true;
  }

  Future<void> _siguiente() async {
    FocusScope.of(context).unfocus();
    if (_paso == 0 && !await _validarPlan()) return;
    if (_paso == 1 && !await _validarPago()) return;
    if (!mounted) return;
    if (_paso < 2) {
      setState(() => _paso++);
    } else {
      await _cobrar();
    }
  }

  void _atras() {
    if (_paso > 0) setState(() => _paso--);
  }

  @override
  Widget build(BuildContext context) {
    final resultado = _resultado;
    if (resultado != null) return _vistaExito(resultado);
    return PopScope(
      canPop: !_cobrando && _paso == 0,
      onPopInvokedWithResult: (hizoPop, _) {
        if (!hizoPop && !_cobrando) _atras();
      },
      child: Scaffold(
        backgroundColor: AppColores.fondo,
        bottomNavigationBar: _cargando
            ? null
            : PieAsistente(
                texto: _paso < 2 ? 'Siguiente' : 'Cobrar ${soles(_totalHoy)}',
                icono: _paso < 2 ? Icons.arrow_forward_rounded : Icons.check_circle_rounded,
                cargando: _cobrando,
                onSiguiente: _siguiente,
                onAtras: _paso > 0 ? _atras : null,
              ),
        body: SafeArea(
          bottom: false,
          child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(AppEspaciado.md),
                  children: [
                    CabeceraApp(titulo: widget.titulo, subtitulo: _m.nombre),
                    const SizedBox(height: AppEspaciado.md),
                    PasosAsistente(pasos: _pasos, actual: _paso),
                    const SizedBox(height: AppEspaciado.md),
                    ...switch (_paso) {
                      0 => _pasoPlan(),
                      1 => _pasoPago(),
                      _ => _pasoComprobante(),
                    },
                    const SizedBox(height: AppEspaciado.lg),
                  ],
                ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Paso: plan

  List<Widget> _pasoPlan() => [
    if (widget.modoFuturo) ...[_avisoFuturo(), const SizedBox(height: AppEspaciado.md)],
    BloquePaso(
      children: [
        const TituloPaso('¿Qué plan toma?', ayuda: 'Toca uno.'),
        if (_membresias.isEmpty)
          const Text('No hay membresías activas en esta sede', style: TextStyle(color: AppColores.textoSecundario)),
        for (final m in _membresias) ...[
          OpcionGrande(
            icono: Icons.card_membership_rounded,
            titulo: m.nombre,
            detalle: _duracionPlan(m),
            dato: soles(m.precio),
            elegida: _membresia?.id == m.id,
            onTap: () => _elegirMembresia(m),
          ),
          const SizedBox(height: AppEspaciado.sm),
        ],
      ],
    ),
    if (_membresia?.esDisciplina ?? false) ...[const SizedBox(height: AppEspaciado.md), _tarjetaGrupos()],
    if (_acompanantes.isNotEmpty) ...[const SizedBox(height: AppEspaciado.md), _tarjetaAcompanantes()],
    if (_membresia != null) ...[
      const SizedBox(height: AppEspaciado.md),
      BloquePaso(
        children: [
          TituloPaso(
            widget.modoFuturo ? '¿Desde cuándo empieza?' : '¿Desde cuándo?',
            ayuda: widget.modoFuturo ? 'Debe ser después de que termine su plan actual.' : 'Normalmente desde hoy.',
          ),
          CampoSelector(
            etiqueta: 'Inicio de la membresía',
            valor: _textoFecha(_fechaInicio),
            icono: Icons.event_outlined,
            onTap: () => _elegirFecha(limite: false),
          ),
        ],
      ),
    ],
  ];

  static String _duracionPlan(MembresiaVenta m) => [
    if (m.duracion > 0) '${m.duracion} ${m.duracion == 1 ? 'mes' : 'meses'}',
    if (m.duracionDias > 0) '${m.duracionDias} ${m.duracionDias == 1 ? 'día' : 'días'}',
    if (m.personasPorPago > 1) 'Promo ${m.personasPorPago}x1',
  ].join(' · ');

  /// "Hoy · 11/12/2026".
  static String _textoFecha(String iso) =>
      iso == fechaIso(DateTime.now()) ? 'Hoy · ${fechaCorta(iso)}' : fechaCorta(iso);

  // ------------------------------------------------------------ Paso: pago

  static IconData _iconoPago(TipoPago t) {
    final n = t.nombre.toLowerCase();
    if (t.esEfectivo) return Icons.payments_rounded;
    if (t.esYape || n.contains('plin')) return Icons.qr_code_2_rounded;
    if (n.contains('tarjeta') || n.contains('pos') || n.contains('visa')) return Icons.credit_card_rounded;
    if (n.contains('transfer') || n.contains('depósito') || n.contains('deposito')) {
      return Icons.account_balance_rounded;
    }
    return Icons.account_balance_wallet_rounded;
  }

  List<Widget> _pasoPago() {
    final minimo = _membresia?.precioMinimo;
    return [
      // Cuánto es.
      Container(
        padding: const EdgeInsets.all(AppEspaciado.md),
        decoration: BoxDecoration(
          gradient: AppColores.degradadoRelleno,
          borderRadius: BorderRadius.circular(AppEspaciado.radio + 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_membresia?.nombre ?? '', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13)),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    soles(_montoTotal ?? 0),
                    style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800),
                  ),
                ),
                if (_puedeEditarTotal && !_editarPrecio)
                  TextButton.icon(
                    onPressed: () => setState(() => _editarPrecio = true),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: const Text('Cambiar precio'),
                  ),
              ],
            ),
            Text('Precio del plan', style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12)),
          ],
        ),
      ),
      if (_editarPrecio) ...[
        const SizedBox(height: AppEspaciado.sm),
        BloquePaso(
          children: [
            TextField(
              controller: _total,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: _alCambiarTotal,
              decoration: InputDecoration(
                labelText: 'Nuevo precio',
                prefixText: 'S/ ',
                prefixIcon: const Icon(Icons.payments_outlined),
                helperText: minimo != null ? 'Mínimo permitido: ${soles(minimo)}' : null,
                errorText: _montoBajoMinimo ? 'No puede bajar de ${soles(minimo!)}' : null,
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: AppEspaciado.md),
      // Con qué paga.
      BloquePaso(
        children: [
          const TituloPaso('¿Cómo paga?'),
          if (_tiposPago.isEmpty)
            const Text('No hay métodos de pago configurados', style: TextStyle(color: AppColores.textoSecundario))
          else
            for (final t in _tiposPago) ...[
              OpcionGrande(
                icono: _iconoPago(t),
                titulo: t.nombre,
                elegida: _tipoPagoId == t.id,
                onTap: () => setState(() => _tipoPagoId = t.id),
              ),
              const SizedBox(height: AppEspaciado.sm),
            ],
          if (_pideOperacion) ...[
            const SizedBox(height: AppEspaciado.sm),
            TextField(
              controller: _operacion,
              inputFormatters: [LengthLimitingTextInputFormatter(50)],
              decoration: InputDecoration(
                labelText: 'N° de operación',
                helperText: 'Está en el comprobante de ${_tipoPago?.nombre ?? 'pago'}',
                prefixIcon: const Icon(Icons.tag_rounded),
              ),
            ),
          ],
          if (_tipoPago?.esYape ?? false) ...[const SizedBox(height: AppEspaciado.md), const TarjetaQrYape()],
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      // Cuánto paga hoy.
      BloquePaso(
        children: [
          const TituloPaso('¿Paga todo ahora?'),
          BotonesEleccion<bool>(
            opciones: const [(true, 'Sí, todo', null), (false, 'Solo una parte', null)],
            elegido: _pagaCompleto,
            onElegir: _cambiarPagaCompleto,
          ),
          if (!_pagaCompleto) ...[
            const SizedBox(height: AppEspaciado.md),
            TextField(
              controller: _inicial,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: _alCambiarInicial,
              decoration: const InputDecoration(
                labelText: '¿Cuánto paga hoy?',
                prefixText: 'S/ ',
                prefixIcon: Icon(Icons.account_balance_wallet_outlined),
              ),
            ),
            const SizedBox(height: AppEspaciado.sm),
            _lineaDeuda(),
            if (_deuda > 0) ...[
              const SizedBox(height: AppEspaciado.sm + 4),
              CampoSelector(
                etiqueta: 'Paga lo que falta hasta el',
                valor: fechaCorta(_fechaLimite),
                icono: Icons.event_busy_outlined,
                onTap: () => _elegirFecha(limite: true),
              ),
            ],
          ],
        ],
      ),
      if (_matricula != null) ...[
        const SizedBox(height: AppEspaciado.md),
        BloquePaso(children: [_bloqueMatricula(_matricula!)]),
      ],
    ];
  }

  // ----------------------------------------------------- Paso: comprobante

  List<Widget> _pasoComprobante() => [
    _tarjetaComprobante(),
    if (_sugerencia != null) ...[const SizedBox(height: AppEspaciado.md), _tarjetaAsesor()],
    const SizedBox(height: AppEspaciado.md),
    BloquePaso(
      children: [
        const TituloPaso('Revisa antes de cobrar'),
        FilaResumen('Plan', _membresia?.nombre ?? ''),
        FilaResumen('Desde', _textoFecha(_fechaInicio)),
        FilaResumen('Paga con', _tipoPago?.nombre ?? ''),
        if (_acompanantes.isNotEmpty)
          FilaResumen('Acompañantes', [for (final a in _acompanantes) a?.nombre ?? ''].join(', ')),
        if (_cobrarMatricula) FilaResumen('Matrícula', soles(_pagoMat)),
        if (_deuda > 0) FilaResumen('Queda debiendo', soles(_deuda), color: AppColores.advertencia),
        const Divider(height: AppEspaciado.lg),
        FilaResumen('Cobra hoy', soles(_totalHoy), fuerte: true),
      ],
    ),
  ];

  Widget _tarjetaGrupos() {
    final grupos = _gruposPlan;
    return BloquePaso(
      children: [
        const TituloPaso('¿A qué grupo entra?', ayuda: 'Queda inscrito como alumno; no necesita reservar sus clases.'),
        if (_cargandoGrupos)
          const Padding(
            padding: EdgeInsets.all(AppEspaciado.md),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (grupos.isEmpty)
          const Text('Este plan no tiene grupos fijos', style: TextStyle(color: AppColores.textoSecundario))
        else
          for (final g in grupos) _opcionGrupo(g),
      ],
    );
  }

  Widget _opcionGrupo(GrupoClase g) {
    final e = _estadosGrupo[g.id] ?? const EstadoGrupo();
    final activo = _grupoId == g.id;
    final etiquetas = [
      if (e.yaAlumno)
        'Ya es su grupo'
      else if (e.lleno)
        'Lleno'
      else if (e.cuposLibres != null)
        '${e.cuposLibres} cupo${e.cuposLibres == 1 ? '' : 's'} libre${e.cuposLibres == 1 ? '' : 's'}',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppEspaciado.sm),
      child: OpcionGrande(
        icono: Icons.groups_rounded,
        titulo: g.nombre,
        detalle: [
          g.textoHorario.isEmpty ? 'Sin horario' : g.textoHorario,
          ...etiquetas,
          for (final a in e.avisos) '⚠ $a',
        ].join('\n'),
        colorDetalle: e.lleno ? AppColores.error : null,
        elegida: activo,
        onTap: e.lleno ? null : () => setState(() => _grupoId = g.id),
      ),
    );
  }

  Widget _tarjetaAcompanantes() => BloquePaso(
    children: [
      TituloPaso(
        '¿Con quién viene? (promo ${_acompanantes.length + 1}x1)',
        ayuda: 'Paga solo ${_m.nombre}. Cada acompañante queda con su propio plan, mismas fechas.',
      ),
      for (var i = 0; i < _acompanantes.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: AppEspaciado.sm),
          child: CampoSelector(
            etiqueta: _acompanantes.length > 1 ? 'Acompañante ${i + 1}' : 'Acompañante',
            valor: _acompanantes[i] == null ? '' : '${_acompanantes[i]!.nombre} · ${_acompanantes[i]!.codigo}',
            icono: Icons.person_add_alt_rounded,
            onTap: () => _elegirAcompanante(i),
            onLimpiar: () => setState(() => _acompanantes = List.of(_acompanantes)..[i] = null),
          ),
        ),
    ],
  );

  Widget _avisoFuturo() => Container(
    padding: const EdgeInsets.all(AppEspaciado.sm + 4),
    decoration: BoxDecoration(
      color: AppColores.azul.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, color: AppColores.azul, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _finActual == null
                ? 'Separa un contrato que iniciará en una fecha posterior a hoy.'
                : 'La membresía actual termina el ${fechaCorta(_finActual)}. '
                      'El nuevo contrato debe iniciar después de esa fecha '
                      '(estará vigente desde el ${fechaCorta(_fechaInicio)}).',
            style: const TextStyle(fontSize: 13, height: 1.3),
          ),
        ),
      ],
    ),
  );

  Widget _lineaDeuda() {
    final hay = _deuda > 0;
    final color = hay ? AppColores.advertencia : AppColores.exito;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      ),
      child: Row(
        children: [
          Icon(hay ? Icons.error_outline_rounded : Icons.check_circle_outline, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(hay ? 'Queda una deuda de' : 'Sin deuda pendiente')),
          Text(
            soles(_deuda),
            style: TextStyle(fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }

  Widget _bloqueMatricula(InfoMatricula info) {
    final bloqueado = !_puedeEditarTotal || info.saldo > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloPaso(info.etiqueta, ayuda: info.nota),
        BotonesEleccion<bool>(
          opciones: const [(false, 'No', null), (true, 'Sí', null)],
          elegido: _cobrarMatricula,
          onElegir: (v) => setState(() => _cobrarMatricula = v),
        ),
        if (_cobrarMatricula) ...[
          const SizedBox(height: AppEspaciado.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _montoMatricula,
                  readOnly: bloqueado,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) => setState(() => _pagoMatricula.text = v),
                  decoration: InputDecoration(labelText: info.saldo > 0 ? 'Saldo' : 'Precio', prefixText: 'S/ '),
                ),
              ),
              const SizedBox(width: AppEspaciado.sm),
              Expanded(
                child: TextField(
                  controller: _pagoMatricula,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Paga hoy', prefixText: 'S/ '),
                ),
              ),
            ],
          ),
          if (_restoMatricula > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Quedará debiendo ${soles(_restoMatricula)} de matrícula',
                style: const TextStyle(fontSize: 12.5, color: AppColores.advertencia),
              ),
            ),
          const SizedBox(height: AppEspaciado.sm),
          Row(
            children: [
              const Expanded(child: Text('Total a cobrar hoy (membresía + matrícula)')),
              Text(soles(_totalHoy), style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _tarjetaComprobante() {
    final esFactura = _tipoComprobante == '01';
    final buscar = _buscandoDoc
        ? const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        : IconButton(icon: const Icon(Icons.search), onPressed: esFactura ? _buscarRuc : _buscarDni);
    return BloquePaso(
      children: [
        const TituloPaso('¿Qué comprobante quiere?', ayuda: 'El ticket es interno: no va a SUNAT.'),
        BotonesEleccion<String>(
          opciones: const [('03', 'Boleta', null), ('01', 'Factura', null), ('NV', 'Ticket', null)],
          elegido: _tipoComprobante,
          onElegir: (t) => setState(() => _tipoComprobante = t),
        ),
        const SizedBox(height: AppEspaciado.md),
        if (esFactura) ...[
          TextField(
            controller: _ruc,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
            onSubmitted: (_) => _buscarRuc(),
            decoration: InputDecoration(
              labelText: 'RUC',
              prefixIcon: const Icon(Icons.domain_outlined),
              suffixIcon: buscar,
            ),
          ),
          const SizedBox(height: AppEspaciado.sm + 6),
          TextField(
            controller: _razonSocial,
            decoration: const InputDecoration(labelText: 'Razón social'),
          ),
          const SizedBox(height: AppEspaciado.sm + 6),
          TextField(
            controller: _direccionFactura,
            decoration: const InputDecoration(labelText: 'Dirección'),
          ),
        ] else ...[
          TextField(
            controller: _dni,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
            onSubmitted: (_) => _buscarDni(),
            decoration: InputDecoration(
              labelText: 'DNI',
              prefixIcon: const Icon(Icons.badge_outlined),
              suffixIcon: buscar,
            ),
          ),
          const SizedBox(height: AppEspaciado.sm + 6),
          TextField(
            controller: _nombreBoleta,
            decoration: const InputDecoration(labelText: 'Nombre del cliente'),
          ),
        ],
      ],
    );
  }

  Widget _tarjetaAsesor() {
    final elegido = _asesorElegido ?? _usuarioId;
    final asesor = _asesoresVenta.where((a) => a.id == elegido).firstOrNull;
    final s = _sugerencia!;
    final String detalle;
    if (_asesorCrm != null) {
      detalle = elegido == _asesorCrm
          ? '${s.asesorNombre.isEmpty ? 'Otro asesor' : s.asesorNombre} lo tiene en su CRM'
          : 'El CRM lo atribuye a ${s.asesorNombre.isEmpty ? 'otro asesor' : s.asesorNombre}: el cambio queda registrado con su motivo';
    } else if (elegido != _usuarioId) {
      detalle = 'La venta quedará a nombre del asesor elegido';
    } else {
      detalle = 'Si otra persona atendió al cliente, elígela aquí; si no, la venta es tuya';
    }
    return BloquePaso(
      children: [
        TituloPaso('¿Quién hizo la venta?', ayuda: _asesorBloqueado ? 'Asignado por el CRM' : null),
        CampoSelector(
          etiqueta: 'Asesor',
          valor: asesor?.texto ?? (elegido == _usuarioId ? 'Yo' : ''),
          icono: _asesorBloqueado ? Icons.lock_outline : Icons.support_agent_rounded,
          onTap: () async {
            if (_asesorBloqueado) return;
            final (ok, id) = await elegirAsesor(context, asesores: _asesoresVenta, titulo: 'Asesor de la venta');
            if (ok && mounted) setState(() => _asesorElegido = id);
          },
        ),
        const SizedBox(height: 6),
        Text(detalle, style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario)),
        if (_pideMotivo && !_asesorBloqueado) ...[
          const SizedBox(height: AppEspaciado.sm + 4),
          TextField(
            controller: _motivo,
            decoration: const InputDecoration(labelText: 'Motivo del cambio de asesor'),
          ),
        ],
      ],
    );
  }

  // --------------------------------------------------------- Pago listo

  Widget _vistaExito(ResultadoCobro r) {
    final acompanantes = [for (final a in _acompanantes) a!.nombre];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (hizoPop, _) {
        if (!hizoPop) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        backgroundColor: AppColores.fondo,
        bottomNavigationBar: PieBoton(
          texto: 'Cerrar',
          icono: Icons.done_rounded,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.all(AppEspaciado.lg),
            children: [
              const SizedBox(height: AppEspaciado.lg),
              const Icon(Icons.check_circle_rounded, size: 64, color: AppColores.exito),
              const SizedBox(height: AppEspaciado.sm),
              const Text(
                '¡Pago registrado!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColores.exito),
              ),
              const SizedBox(height: 4),
              Text(
                '${_m.nombre} · ${_membresia?.nombre ?? ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColores.textoSecundario),
              ),
              if (acompanantes.isNotEmpty) ...[
                const SizedBox(height: AppEspaciado.sm),
                Text(
                  'También ${acompanantes.length > 1 ? 'quedaron registrados' : 'quedó registrado'} '
                  '${acompanantes.join(', ')} con este pago.',
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: AppEspaciado.sm),
              Text(
                r.comprobanteNumero.isNotEmpty
                    ? 'Comprobante ${r.comprobanteNumero} generado. Puedes imprimirlo desde el panel web.'
                    : r.comprobanteMensaje,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: r.comprobanteNumero.isNotEmpty ? AppColores.textoSecundario : AppColores.advertencia,
                ),
              ),
              const SizedBox(height: AppEspaciado.lg),
              RegistrarBiometrico(personas: _personasBiometrico),
            ],
          ),
        ),
      ),
    );
  }
}

/// Busca al acompañante 2x1 por nombre o DNI, o lo registra si aún no es socio.
class _HojaAcompanante extends StatefulWidget {
  final RepositorioRegistroMiembro repo;
  final int pagadorId;

  const _HojaAcompanante({required this.repo, required this.pagadorId});

  @override
  State<_HojaAcompanante> createState() => _HojaAcompananteState();
}

class _HojaAcompananteState extends State<_HojaAcompanante> {
  List<MiembroBusqueda> _resultados = const [];
  bool _buscando = false;
  int _consulta = 0;

  Future<void> _buscar(String texto) async {
    final q = texto.trim();
    if (q.length < 2) return;
    final mia = ++_consulta;
    setState(() => _buscando = true);
    final r = await widget.repo.buscarMiembros(q).catchError((_) => <MiembroBusqueda>[]);
    if (!mounted || mia != _consulta) return;
    setState(() {
      // Fuera quien paga: no puede ser su propio acompañante.
      _resultados = r.where((m) => m.id != widget.pagadorId).toList();
      _buscando = false;
    });
  }

  Future<void> _registrarNuevo() async {
    final nuevo = await Navigator.of(context)
        .push<MiembroRegistrado>(MaterialPageRoute(builder: (_) => const NuevoMiembroScreen(soloRegistrar: true)));
    if (nuevo == null || !mounted) return;
    Navigator.of(context).pop(MiembroBusqueda(id: nuevo.id, nombre: nuevo.nombre, codigo: nuevo.codigo));
  }

  @override
  Widget build(BuildContext context) {
    return HojaModerna(
      icono: Icons.group_add_rounded,
      titulo: 'Acompañante',
      subtitulo: 'Búscalo si ya es socio o regístralo',
      pie: OutlinedButton.icon(
        onPressed: _registrarNuevo,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Registrar nuevo'),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            onChanged: _buscar,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Nombre o DNI del acompañante',
              suffixIcon: _buscando
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: AppEspaciado.sm),
          if (_resultados.isEmpty && !_buscando)
            const Padding(
              padding: EdgeInsets.all(AppEspaciado.md),
              child: Text(
                'Escribe el nombre o el DNI para buscar',
                style: TextStyle(color: AppColores.textoSecundario),
              ),
            ),
          for (final m in _resultados)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(m.nombre),
              subtitle: Text('DNI: ${m.codigo.isEmpty ? '—' : m.codigo}'),
              onTap: () => Navigator.of(context).pop(m),
            ),
        ],
      ),
    );
  }
}
