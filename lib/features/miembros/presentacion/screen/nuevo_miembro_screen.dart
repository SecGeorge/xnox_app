import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:xnox_app/features/caja/presentacion/caja_cerrada.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/miembros/datos/repositorio_registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/validaciones_registro.dart';
import 'package:xnox_app/features/miembros/presentacion/screen/cobrar_membresia_screen.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/piezas_asistente.dart';
import 'package:xnox_app/features/miembros/presentacion/widget/piezas_registro.dart';

/// Registrar un socio desde la app del personal. Mismo formulario y mismas
/// validaciones que Miembros › Nuevo del panel web (FormMiembro.vue +
/// NuevoMiembro.vue): datos personales, contacto de emergencia y foto.
///
/// Al terminar ofrece cobrar la membresía y, tras el cobro, registrar la
/// huella o el rostro en el biométrico de la sede.
///
/// Con [soloRegistrar] (acompañante de una promoción 2x1) no sigue al cobro:
/// cierra devolviendo el [MiembroRegistrado].
class NuevoMiembroScreen extends StatefulWidget {
  final bool soloRegistrar;

  /// Para pruebas; por defecto el del servidor.
  final RepositorioRegistroMiembro? repo;

  const NuevoMiembroScreen({super.key, this.soloRegistrar = false, this.repo});

  @override
  State<NuevoMiembroScreen> createState() => _NuevoMiembroScreenState();
}

class _NuevoMiembroScreenState extends State<NuevoMiembroScreen> {
  late final _repo = widget.repo ?? RepositorioRegistroMiembro();
  final _f = FormularioMiembro();

  final _codigo = TextEditingController();
  final _nombre = TextEditingController();
  final _paterno = TextEditingController();
  final _materno = TextEditingController();
  final _telefono = TextEditingController();
  final _direccion = TextEditingController();
  final _enfermedad = TextEditingController();
  final _institucion = TextEditingController();
  final _nombreContacto = TextEditingController();
  final _telefonoContacto = TextEditingController();
  TextEditingController? _urbanizacionCtrl;

  int _paso = 0;
  Permisos _permisos = Permisos.desde('', 0);
  List<Urbanizacion> _urbanizaciones = const [];
  List<Asesor> _asesores = const [];
  ReglasAsesor _reglas = const ReglasAsesor();
  Map<String, String> _errores = const {};
  String? _errorCodigo;
  bool _buscando = false;
  bool _registrando = false;
  Uint8List? _foto;

  bool get _cobrarSinCaja => _permisos.enRol(PermisosEspeciales.cobrarSinCaja);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [
      _codigo,
      _nombre,
      _paterno,
      _materno,
      _telefono,
      _direccion,
      _enfermedad,
      _institucion,
      _nombreContacto,
      _telefonoContacto,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    final permisos = await Permisos.cargar();
    if (!mounted) return;
    setState(() => _permisos = permisos);

    // Lo mismo que el web al abrir el formulario: aviso de caja cerrada y de
    // plan lleno (no bloquean; se vuelve a comprobar al registrar).
    _avisarSiPlanLleno();
    if (!widget.soloRegistrar) _avisarSiCajaCerrada();

    _repo
        .urbanizaciones()
        .then((l) {
          if (mounted) setState(() => _urbanizaciones = l);
        })
        .catchError((_) {});
    _cargarAsesores();
  }

  /// Asesores de la sede y si el rol obliga a elegir uno. Si quien registra
  /// es asesor, se propone a sí mismo (como el web).
  Future<void> _cargarAsesores() async {
    try {
      final (lista, reglas) = await _repo.asesoresCliente();
      final yo = await _repo.usuarioId();
      if (!mounted) return;
      setState(() {
        _asesores = lista;
        _reglas = reglas;
        if (reglas.esAsesor &&
            _f.asesorClienteId == null &&
            lista.any((a) => a.id == yo)) {
          _f.asesorClienteId = yo;
        }
      });
    } catch (_) {
      // Sin el módulo de asesores el campo no sale.
    }
  }

  Future<void> _avisarSiPlanLleno() async {
    final plan = await _repo.estadoPlan().catchError((_) => null);
    if (!mounted || plan?.mensajeSinCupo == null) return;
    await avisar(
      context,
      titulo: 'Límite del plan',
      mensaje: plan!.mensajeSinCupo!,
      icono: Icons.groups_rounded,
    );
  }

  Future<void> _avisarSiCajaCerrada() async {
    final abierta = await _repo.cajaAbierta().catchError((_) => true);
    if (!mounted || abierta || _cobrarSinCaja) return;
    await avisarCajaCerrada(context, accion: 'registrar miembros y pagos');
  }

  // ---------------------------------------------------------------- Código

  Future<void> _buscarCodigo() async {
    final codigo = _codigo.text.trim();
    if (codigo.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _buscando = true);
    try {
      // Antes de consultar RENIEC se avisa si el código ya es de un socio.
      final existente = await _repo.verificarCodigo(codigo);
      if (!mounted) return;
      if (existente != null) {
        setState(
          () => _errorCodigo = existente.esRenovable
              ? 'Ya registrado (membresía vencida)'
              : 'Este código ya está registrado',
        );
        await avisar(
          context,
          titulo: existente.esRenovable ? 'Miembro ya registrado' : 'Alerta',
          mensaje: existente.mensaje,
        );
        return;
      }
      setState(() => _errorCodigo = null);
      final persona = await _repo.buscarDni(codigo);
      if (!mounted) return;
      if (persona == null) {
        mostrarMensaje(
          context,
          'El DNI no existe, inserte un dni valido',
          tipo: TipoMensaje.advertencia,
        );
        return;
      }
      setState(() {
        _nombre.text = persona.nombres;
        _paterno.text = persona.apellidoPaterno;
        _materno.text = persona.apellidoMaterno;
        if (persona.dni.isNotEmpty) _codigo.text = persona.dni;
        _errores = Map.of(_errores)
          ..remove('nombre')
          ..remove('apellidoPaterno')
          ..remove('apellidoMaterno');
      });
      mostrarMensaje(
        context,
        'Se encontró correctamente el usuario',
        tipo: TipoMensaje.exito,
      );
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  // ----------------------------------------------------------------- Pasos

  void _volcarCampos() {
    _f
      ..codigo = _codigo.text.trim()
      ..nombre = _nombre.text.trim()
      ..apellidoPaterno = _paterno.text.trim()
      ..apellidoMaterno = _materno.text.trim()
      ..telefono = _telefono.text.trim()
      ..direccion = _direccion.text.trim()
      ..enfermedad = _f.sufreEnfermedad ? _enfermedad.text.trim() : ''
      ..institucion = _f.tieneSeguro ? _institucion.text.trim() : ''
      ..nombreContacto = _nombreContacto.text.trim()
      ..telefonoContacto = _telefonoContacto.text.trim();
    // Urbanización escrita y no elegida de la lista: si coincide con una
    // existente se usa esa; si no, se crea al guardar.
    final texto = _urbanizacionCtrl?.text.trim() ?? '';
    if (texto.isEmpty) {
      _f
        ..urbanizacionId = null
        ..urbanizacionNombre = '';
    } else {
      final existente = _urbanizaciones
          .where((u) => u.nombre.toUpperCase() == texto.toUpperCase())
          .firstOrNull;
      _f
        ..urbanizacionId = existente?.id
        ..urbanizacionNombre = existente == null ? texto.toUpperCase() : '';
    }
  }

  bool get _muestraAsesor => _asesores.isNotEmpty || _reglas.obligatorio;

  void _continuar() {
    _volcarCampos();
    if (_paso == 0) {
      final errores = ValidacionesRegistro.datosPersonales(
        _f,
        asesorObligatorio: _reglas.obligatorio,
      );
      setState(() => _errores = errores);
      if (errores.isNotEmpty) {
        mostrarMensaje(
          context,
          'Completa los campos obligatorios',
          tipo: TipoMensaje.advertencia,
        );
        return;
      }
    }
    if (_paso < 2) {
      setState(() => _paso++);
    } else {
      _registrar();
    }
  }

  Future<bool> _volver() async {
    if (_paso > 0) {
      setState(() => _paso--);
      return false;
    }
    return true;
  }

  Future<void> _registrar() async {
    _volcarCampos();
    setState(() => _registrando = true);
    try {
      // NuevoMiembro.vue: sin caja abierta no se registra (salvo el permiso
      // «Cobrar con la caja cerrada»). El acompañante 2x1 se registra dentro
      // de un cobro que ya exige su caja.
      if (!widget.soloRegistrar) {
        final abierta = await _repo.cajaAbierta();
        if (!mounted) return;
        if (!abierta && !_cobrarSinCaja) {
          final abrio = await avisarCajaCerrada(
            context,
            accion: 'registrar el miembro',
          );
          if (!abrio || !mounted) return;
        }
      }

      // El código no se puede repetir: solo pasa un socio con la membresía
      // vencida (el backend lo reutiliza para renovarle).
      final existente = await _repo.verificarCodigo(_f.codigo);
      if (!mounted) return;
      final errorCodigo = ValidacionesRegistro.codigoRegistrado(existente);
      if (errorCodigo != null) {
        setState(() {
          _errorCodigo = 'Este código ya está registrado';
          _paso = 0;
        });
        await avisar(context, titulo: 'Alerta', mensaje: errorCodigo);
        return;
      }

      final r = await _repo.registrar(_f);
      if (!mounted) return;
      if (!r.exito) {
        await avisar(
          context,
          titulo: r.planLleno ? 'Límite del plan' : 'Alerta',
          mensaje: r.mensaje,
          icono: r.planLleno ? Icons.groups_rounded : Icons.info_outline,
        );
        return;
      }
      if (r.reutilizado && r.mensaje.isNotEmpty) {
        await avisar(context, titulo: 'Alerta', mensaje: r.mensaje);
        if (!mounted) return;
      }
      final registrado = MiembroRegistrado(
        id: r.id!,
        matricula: r.matricula,
        nombre: _f.nombreCompleto,
        codigo: _f.codigo,
      );
      if (widget.soloRegistrar) {
        Navigator.of(context).pop(registrado);
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => _MiembroRegistradoScreen(
            miembro: registrado,
            puedeCobrar: _permisos.tiene(PermisosMovil.pagosRegistrar),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  // ------------------------------------------------------------------ Foto

  Future<void> _elegirFoto() async {
    final origen = await mostrarHojaModerna<ImageSource>(
      context,
      builder: (ctx) => HojaModerna(
        icono: Icons.photo_camera_rounded,
        titulo: 'Foto del miembro',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (origen == null) return;
    final foto = await ImagePicker().pickImage(
      source: origen,
      maxWidth: 900,
      imageQuality: 80,
      preferredCameraDevice: CameraDevice.front,
    );
    if (foto == null) return;
    final bytes = await foto.readAsBytes();
    if (!mounted) return;
    final error = ValidacionesRegistro.foto(bytes.length);
    if (error != null) {
      mostrarMensaje(context, error, tipo: TipoMensaje.advertencia);
      return;
    }
    setState(() {
      _foto = bytes;
      _f.imagen = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    });
  }

  // ----------------------------------------------------------------- Vista

  /// Fecha de nacimiento, dirección, urbanización y asesor opcional: se
  /// muestran solo si se piden (o si ya tienen algo).
  bool _masDatos = false;

  static const _pasos = ['Datos', 'Salud', 'Foto'];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _paso == 0 && !_registrando,
      onPopInvokedWithResult: (hizoPop, _) {
        if (!hizoPop && !_registrando) _volver();
      },
      child: Scaffold(
        backgroundColor: AppColores.fondo,
        bottomNavigationBar: PieAsistente(
          texto: _paso < 2 ? 'Siguiente' : 'Registrar miembro',
          icono: _paso < 2 ? Icons.arrow_forward_rounded : Icons.check_circle_rounded,
          cargando: _registrando,
          onSiguiente: _continuar,
          onAtras: _paso > 0 ? _volver : null,
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.all(AppEspaciado.md),
            children: [
              CabeceraApp(
                titulo: widget.soloRegistrar ? 'Registrar acompañante' : 'Registrar miembro',
                subtitulo: 'Paso ${_paso + 1} de 3',
              ),
              const SizedBox(height: AppEspaciado.md),
              PasosAsistente(pasos: _pasos, actual: _paso),
              const SizedBox(height: AppEspaciado.md),
              ...switch (_paso) {
                0 => _pasoDatos(),
                1 => _pasoContacto(),
                _ => _pasoFoto(),
              },
              const SizedBox(height: AppEspaciado.lg),
            ],
          ),
        ),
      ),
    );
  }

  Widget _espacio() => const SizedBox(height: AppEspaciado.sm + 6);

  TextField _texto(
    TextEditingController c,
    String etiqueta, {
    String? campo,
    IconData? icono,
    bool mayusculas = true,
    int? largo,
    TextInputType? teclado,
    bool soloDigitos = false,
  }) => TextField(
    controller: c,
    keyboardType: teclado,
    textCapitalization: mayusculas ? TextCapitalization.characters : TextCapitalization.none,
    textInputAction: TextInputAction.next,
    inputFormatters: [
      if (mayusculas) const MayusculasFormatter(),
      if (soloDigitos) FilteringTextInputFormatter.digitsOnly,
      if (largo != null) LengthLimitingTextInputFormatter(largo),
    ],
    onChanged: campo == null || !_errores.containsKey(campo)
        ? null
        : (_) => setState(() => _errores = Map.of(_errores)..remove(campo)),
    decoration: InputDecoration(
      labelText: etiqueta,
      prefixIcon: icono == null ? null : Icon(icono),
      errorText: campo == null ? null : _errores[campo],
    ),
  );

  Widget _campoAsesor({required bool obligatorio}) {
    final asesor = _asesores.where((a) => a.id == _f.asesorClienteId).firstOrNull;
    return CampoSelector(
      etiqueta: obligatorio ? 'Asesor del cliente' : 'Asesor del cliente (opcional)',
      valor: asesor?.texto ?? '',
      icono: Icons.support_agent_rounded,
      error: _errores['asesor'],
      onLimpiar: () => setState(() => _f.asesorClienteId = null),
      onTap: () async {
        if (_asesores.isEmpty) {
          mostrarMensaje(
            context,
            'No hay usuarios con el permiso «Ser asesor de clientes»',
            tipo: TipoMensaje.advertencia,
          );
          return;
        }
        final (elegido, id) = await elegirAsesor(
          context,
          asesores: _asesores,
          titulo: 'Asesor del cliente',
          permitirNinguno: !obligatorio,
        );
        if (elegido && mounted) {
          setState(() {
            _f.asesorClienteId = id;
            _errores = Map.of(_errores)..remove('asesor');
          });
        }
      },
    );
  }

  List<Widget> _pasoDatos() {
    final hayOpcionales = _f.fechaNacimiento != null ||
        _direccion.text.isNotEmpty ||
        (_urbanizacionCtrl?.text.isNotEmpty ?? false) ||
        (!_reglas.obligatorio && _f.asesorClienteId != null);
    final verOpcionales = _masDatos || hayOpcionales;
    return [
      // 1. DNI: al buscarlo se llenan solos los nombres.
      BloquePaso(
        children: [
          const TituloPaso('DNI del cliente', ayuda: 'Escríbelo y toca Buscar: los nombres se llenan solos.'),
          TextField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
            inputFormatters: [const MayusculasFormatter(), LengthLimitingTextInputFormatter(10)],
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _buscarCodigo(),
            onChanged: (_) {
              if (_errorCodigo != null || _errores.containsKey('codigo')) {
                setState(() {
                  _errorCodigo = null;
                  _errores = Map.of(_errores)..remove('codigo');
                });
              }
            },
            decoration: InputDecoration(
              hintText: 'Ej. 45879632',
              prefixIcon: const Icon(Icons.badge_outlined),
              errorText: _errorCodigo ?? _errores['codigo'],
              errorMaxLines: 2,
            ),
          ),
          const SizedBox(height: AppEspaciado.sm),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _buscando ? null : _buscarCodigo,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppEspaciado.radioSm)),
              ),
              icon: _buscando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search_rounded),
              label: Text(_buscando ? 'Buscando…' : 'Buscar DNI'),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      // 2. Lo obligatorio.
      BloquePaso(
        children: [
          const TituloPaso('Datos del cliente'),
          _texto(_nombre, 'Nombres', campo: 'nombre', icono: Icons.person_outline),
          _espacio(),
          _texto(_paterno, 'Apellido paterno', campo: 'apellidoPaterno'),
          _espacio(),
          _texto(_materno, 'Apellido materno', campo: 'apellidoMaterno'),
          _espacio(),
          _texto(
            _telefono,
            'Celular',
            campo: 'telefono',
            icono: Icons.phone_outlined,
            mayusculas: false,
            largo: 9,
            teclado: TextInputType.phone,
            soloDigitos: true,
          ),
          _espacio(),
          const Text('Sexo', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          BotonesEleccion<String>(
            opciones: const [('M', 'Hombre', Icons.male_rounded), ('F', 'Mujer', Icons.female_rounded)],
            elegido: _f.genero,
            error: _errores['genero'] != null,
            onElegir: (g) => setState(() {
              _f.genero = g;
              _errores = Map.of(_errores)..remove('genero');
            }),
          ),
          if (_errores['genero'] != null)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text('Elige hombre o mujer', style: TextStyle(color: AppColores.error, fontSize: 12)),
            ),
          if (_reglas.obligatorio) ...[
            _espacio(),
            _campoAsesor(obligatorio: true),
          ],
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      // 3. Lo opcional, plegado.
      BloquePaso(
        children: [
          InkWell(
            onTap: hayOpcionales ? null : () => setState(() => _masDatos = !_masDatos),
            borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
            child: Row(
              children: [
                const Expanded(
                  child: TituloPaso(
                    'Más datos (opcional)',
                    ayuda: 'Cumpleaños, dirección y urbanización',
                  ),
                ),
                if (!hayOpcionales)
                  Icon(
                    verOpcionales ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    color: AppColores.textoSecundario,
                  ),
              ],
            ),
          ),
          if (verOpcionales) ...[
            CampoSelector(
              etiqueta: 'Fecha de nacimiento',
              valor: fechaCorta(_f.fechaNacimiento),
              icono: Icons.cake_outlined,
              onTap: _elegirNacimiento,
              onLimpiar: () => setState(() => _f.fechaNacimiento = null),
            ),
            _espacio(),
            _texto(_direccion, 'Dirección', icono: Icons.home_outlined),
            _espacio(),
            _campoUrbanizacion(),
            if (_muestraAsesor && !_reglas.obligatorio) ...[
              _espacio(),
              _campoAsesor(obligatorio: false),
            ],
          ],
        ],
      ),
    ];
  }

  Future<void> _elegirNacimiento() async {
    final hoy = DateTime.now();
    final actual = DateTime.tryParse(_f.fechaNacimiento ?? '');
    final fecha = await showDatePicker(
      context: context,
      initialDate: actual ?? DateTime(hoy.year - 20, hoy.month, hoy.day),
      firstDate: DateTime(1900),
      lastDate: hoy,
      // Se abre por año: es más rápido que retroceder mes a mes.
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Fecha de nacimiento',
    );
    if (fecha != null) setState(() => _f.fechaNacimiento = fechaIso(fecha));
  }

  /// Se elige del mantenedor o se escribe (si no existe se crea al guardar).
  Widget _campoUrbanizacion() {
    return Autocomplete<Urbanizacion>(
      displayStringForOption: (u) => u.nombre,
      optionsBuilder: (v) {
        final q = v.text.trim().toUpperCase();
        if (q.isEmpty) return _urbanizaciones;
        return _urbanizaciones.where(
          (u) => u.nombre.toUpperCase().contains(q),
        );
      },
      onSelected: (u) => _f.urbanizacionId = u.id,
      fieldViewBuilder: (context, ctrl, foco, alEnviar) {
        _urbanizacionCtrl = ctrl;
        return TextField(
          controller: ctrl,
          focusNode: foco,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: const [MayusculasFormatter()],
          onSubmitted: (_) => alEnviar(),
          decoration: const InputDecoration(
            labelText: 'Urbanización',
            helperText: 'Elígela de la lista o escribe una nueva',
            prefixIcon: Icon(Icons.location_city_outlined),
          ),
        );
      },
      optionsViewBuilder: (context, alElegir, opciones) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
          color: AppColores.superficie,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 360),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final u in opciones)
                  ListTile(
                    dense: true,
                    title: Text(u.nombre),
                    subtitle: u.distrito.isEmpty ? null : Text(u.distrito),
                    onTap: () => alElegir(u),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _pasoContacto() => [
    BloquePaso(
      children: [
        const TituloPaso('Salud', ayuda: 'Para saber cómo atenderlo si algo pasa.'),
        PreguntaSiNo(
          pregunta: '¿Sufre alguna enfermedad crónica?',
          valor: _f.sufreEnfermedad,
          onCambiar: (v) => setState(() => _f.sufreEnfermedad = v),
        ),
        if (_f.sufreEnfermedad) ...[
          const SizedBox(height: AppEspaciado.sm),
          _texto(_enfermedad, '¿Cuál? Ej. asma, diabetes'),
        ],
        const SizedBox(height: AppEspaciado.md),
        PreguntaSiNo(
          pregunta: '¿Tiene seguro médico?',
          valor: _f.tieneSeguro,
          onCambiar: (v) => setState(() => _f.tieneSeguro = v),
        ),
        if (_f.tieneSeguro) ...[
          const SizedBox(height: AppEspaciado.sm),
          _texto(_institucion, '¿Cuál? Ej. EsSalud, Rímac'),
        ],
      ],
    ),
    const SizedBox(height: AppEspaciado.md),
    BloquePaso(
      children: [
        const TituloPaso('Contacto de emergencia (opcional)', ayuda: 'A quién llamar en caso de accidente.'),
        _texto(_nombreContacto, 'Nombre completo', icono: Icons.contact_emergency_outlined),
        _espacio(),
        _texto(
          _telefonoContacto,
          'Celular',
          icono: Icons.phone_outlined,
          mayusculas: false,
          largo: 9,
          teclado: TextInputType.phone,
          soloDigitos: true,
        ),
      ],
    ),
  ];

  List<Widget> _pasoFoto() => [
    BloquePaso(
      children: [
        const TituloPaso('Foto (opcional)', ayuda: 'Sirve para reconocerlo en recepción.'),
        Center(
          child: GestureDetector(
            onTap: _elegirFoto,
            child: CircleAvatar(
              radius: 64,
              backgroundColor: AppColores.primario.withValues(alpha: 0.08),
              backgroundImage: _foto == null ? null : MemoryImage(_foto!),
              child: _foto == null ? Icon(Icons.add_a_photo_outlined, size: 36, color: AppColores.primario) : null,
            ),
          ),
        ),
        const SizedBox(height: AppEspaciado.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _elegirFoto,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(_foto == null ? 'Tomar o elegir foto' : 'Cambiar foto'),
            ),
            if (_foto != null) ...[
              const SizedBox(width: AppEspaciado.sm),
              TextButton(
                onPressed: () => setState(() {
                  _foto = null;
                  _f.imagen = null;
                }),
                child: const Text('Quitar'),
              ),
            ],
          ],
        ),
      ],
    ),
    const SizedBox(height: AppEspaciado.md),
    BloquePaso(
      children: [
        const TituloPaso('Revisa antes de registrar'),
        _Resumen(f: _f),
      ],
    ),
  ];
}

/// Repaso de lo escrito antes de registrar.
class _Resumen extends StatelessWidget {
  final FormularioMiembro f;
  const _Resumen({required this.f});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FilaResumen('DNI', f.codigo),
        FilaResumen('Nombre', f.nombreCompleto),
        FilaResumen('Celular', f.telefono),
        FilaResumen('Sexo', f.genero == 'M' ? 'Hombre' : (f.genero == 'F' ? 'Mujer' : '')),
        if (f.fechaNacimiento != null) FilaResumen('Nacimiento', fechaCorta(f.fechaNacimiento)),
        if (f.sufreEnfermedad) FilaResumen('Enfermedad', f.enfermedad),
        if (f.tieneSeguro) FilaResumen('Seguro', f.institucion),
        if (f.nombreContacto.isNotEmpty) FilaResumen('Emergencia', '${f.nombreContacto} ${f.telefonoContacto}'.trim()),
      ],
    );
  }
}

/// Paso final del alta (diálogo "Miembro registrado" del web): matrícula y
/// la opción de cobrar la membresía ahora o en la primera visita.
class _MiembroRegistradoScreen extends StatelessWidget {
  final MiembroRegistrado miembro;
  final bool puedeCobrar;

  const _MiembroRegistradoScreen({
    required this.miembro,
    required this.puedeCobrar,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColores.fondo,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppEspaciado.lg),
          children: [
            const SizedBox(height: AppEspaciado.xl),
            const Icon(
              Icons.check_circle_rounded,
              size: 72,
              color: AppColores.exito,
            ),
            const SizedBox(height: AppEspaciado.md),
            Text(
              'Miembro registrado',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColores.textoPrincipal,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              miembro.nombre,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColores.textoSecundario),
            ),
            const SizedBox(height: AppEspaciado.lg),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: AppColores.primario,
                borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
              ),
              child: Column(
                children: [
                  Text(
                    'Matrícula',
                    style: TextStyle(
                      color: AppColores.sobreRelleno.withValues(alpha: 0.8),
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    miembro.matricula,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppEspaciado.md),
            const Text(
              'Ahora cobra su membresía. Después del pago podrás registrar su huella o rostro.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColores.textoSecundario, height: 1.35),
            ),
            const SizedBox(height: AppEspaciado.xl),
            if (puedeCobrar)
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => CobrarMembresiaScreen(miembro: miembro),
                    ),
                  ),
                  icon: const Icon(Icons.payments_rounded),
                  label: const Text('Cobrar membresía'),
                ),
              )
            else
              const Text(
                'Tu rol no puede registrar pagos desde la app: cóbralo desde el panel web.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColores.advertencia),
              ),
            const SizedBox(height: AppEspaciado.sm),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Cobrar después'),
            ),
          ],
        ),
      ),
    );
  }
}
