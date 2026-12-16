import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/miembro.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';
import 'package:xnox_app/features/miembros/dominio/validaciones_registro.dart';

FormularioMiembro _completo() => FormularioMiembro()
  ..codigo = '76537926'
  ..nombre = 'JUAN'
  ..apellidoPaterno = 'PEREZ'
  ..apellidoMaterno = 'LOPEZ'
  ..telefono = '987654321'
  ..genero = 'M';

const _plan = MembresiaVenta(
  id: 1,
  nombre: '1 mes',
  precio: 89,
  precioMinimo: 80,
  duracion: 1,
);

String? _pago({
  MembresiaVenta? membresia = _plan,
  int? tipoPagoId = 2,
  String? errorOperacion,
  double? total = 89,
  double inicial = 89,
  bool matricula = false,
  double montoMatricula = 0,
  double pagoMatricula = 0,
  String? limite,
}) => ValidacionesRegistro.pago(
  membresia: membresia,
  tipoPagoId: tipoPagoId,
  errorOperacion: errorOperacion,
  montoTotal: total,
  montoInicial: inicial,
  cobrarMatricula: matricula,
  montoMatricula: montoMatricula,
  pagoMatricula: pagoMatricula,
  fechaInicio: '2026-12-10',
  fechaLimitePago: limite,
);

void main() {
  group('Datos personales (FormMiembro.vue)', () {
    test('completo pasa', () {
      expect(
        ValidacionesRegistro.datosPersonales(
          _completo(),
          asesorObligatorio: false,
        ),
        isEmpty,
      );
    });

    test('exige código, nombres, apellidos, teléfono y género', () {
      final e = ValidacionesRegistro.datosPersonales(
        FormularioMiembro(),
        asesorObligatorio: false,
      );
      expect(
        e.keys,
        containsAll([
          'codigo',
          'nombre',
          'apellidoPaterno',
          'apellidoMaterno',
          'telefono',
          'genero',
        ]),
      );
      expect(e['nombre'], 'Debes colocar este campo.');
    });

    test('asesor solo obligatorio si el rol lo exige', () {
      final f = _completo();
      expect(
        ValidacionesRegistro.datosPersonales(f, asesorObligatorio: true)['asesor'],
        'Elige el asesor del cliente.',
      );
      f.asesorClienteId = 33;
      expect(
        ValidacionesRegistro.datosPersonales(f, asesorObligatorio: true),
        isEmpty,
      );
    });

    test('foto menor a 5 MB', () {
      expect(ValidacionesRegistro.foto(4999999), isNull);
      expect(ValidacionesRegistro.foto(5000000), isNotNull);
    });

    test('urbanización escrita viaja por nombre; elegida, por id', () {
      final f = _completo()..urbanizacionNombre = 'nueva urb';
      var p = f.aPayload(sucursalId: 2, usuarioId: 1);
      expect(p['urbanizacion_id'], isNull);
      expect(p['urbanizacion_nombre'], 'NUEVA URB');
      f.urbanizacionId = 10;
      p = f.aPayload(sucursalId: 2, usuarioId: 1);
      expect(p['urbanizacion_id'], 10);
      expect(p['urbanizacion_nombre'], '');
    });
  });

  group('Código repetido', () {
    // Respuesta real de miembros.php verificar_codigo (BD local).
    final vencido = {
      'existe': true,
      'id': '45',
      'matricula': '2026-JAC-001',
      'miembro_existente_id': 45,
      'matricula_existente': '2026-JAC-001',
      'nombre_completo': 'JACK RICHARD GEORGE SEGUNDO CHAVEZ',
      'voit_message': 'El codigo 76537926 ya pertenece a ...',
      'voit_exito': 3,
    };

    test('libre o con membresía vencida deja registrar', () {
      expect(CodigoExistente.desde({'existe': false}), isNull);
      final e = CodigoExistente.desde(vencido)!;
      expect(e.esRenovable, isTrue);
      expect(e.id, 45);
      expect(ValidacionesRegistro.codigoRegistrado(e), isNull);
    });

    test('con membresía activa bloquea con el mensaje del backend', () {
      final e = CodigoExistente.desde({...vencido, 'voit_exito': 1});
      expect(
        ValidacionesRegistro.codigoRegistrado(e),
        'El codigo 76537926 ya pertenece a ...',
      );
    });
  });

  group('Respuesta de registrar', () {
    test('nuevo', () {
      final r = ResultadoRegistro.desde({'id': 99, 'matricula': '2026-JUA-001'});
      expect(r.exito, isTrue);
      expect(r.id, 99);
      expect(r.reutilizado, isFalse);
    });

    test('reutiliza al de membresía vencida (voit_exito 3)', () {
      final r = ResultadoRegistro.desde({
        'voit_exito': 3,
        'id': '45',
        'matricula': '2026-JAC-001',
        'voit_message': 'ya pertenece',
      });
      expect(r.exito, isTrue);
      expect(r.reutilizado, isTrue);
      expect(r.id, 45);
    });

    test('plan lleno y errores', () {
      final r = ResultadoRegistro.desde({
        'voit_exito': 0,
        'voit_message': 'Sin cupo',
        'voit_plan_lleno': true,
      });
      expect(r.exito, isFalse);
      expect(r.planLleno, isTrue);
      expect(ResultadoRegistro.desde(false).exito, isFalse);
      expect(
        ResultadoRegistro.desde({'voit_exito': 0, 'voit_message': 'Selecciona el género del miembro'}).mensaje,
        'Selecciona el género del miembro',
      );
    });
  });

  group('Pago (RealizarPago.vue)', () {
    test('válido', () => expect(_pago(), isNull));

    test('tipo de pago y N° de operación', () {
      expect(_pago(tipoPagoId: null), 'Elige el tipo de pago');
      expect(_pago(errorOperacion: 'x'), 'x');
    });

    test('total > 0 y no menor al precio mínimo', () {
      expect(_pago(total: 0), 'El monto total debe ser mayor que 0');
      expect(_pago(total: 79.99, inicial: 79.99), contains('precio mínimo'));
      expect(_pago(total: 80, inicial: 80), isNull);
    });

    test('inicial entre 0 y el total', () {
      expect(_pago(inicial: -1), contains('negativo'));
      expect(_pago(inicial: 90), contains('mayor que el monto total'));
    });

    test('con deuda exige fecha límite', () {
      expect(_pago(inicial: 50), 'La fecha límite de pago es obligatoria.');
      expect(_pago(inicial: 50, limite: '2026-12-20'), isNull);
      expect(ValidacionesRegistro.deuda(89, 50), 39);
    });

    test('matrícula', () {
      expect(_pago(matricula: true, montoMatricula: 0), contains('matrícula'));
      expect(
        _pago(matricula: true, montoMatricula: 50, pagoMatricula: 60),
        'Lo que paga hoy de matrícula no puede superar su monto',
      );
      expect(_pago(matricula: true, montoMatricula: 50, pagoMatricula: 20), isNull);
    });

    test('N° de operación solo si el rol lo pide y no es efectivo', () {
      expect(
        ValidacionesRegistro.numeroOperacion(
          rolPideOperacion: true,
          nombreTipoPago: 'Yape',
          numero: ' ',
        ),
        'Ingresa el N° de operación del pago con Yape',
      );
      expect(
        ValidacionesRegistro.numeroOperacion(
          rolPideOperacion: true,
          nombreTipoPago: 'Efectivo',
          numero: '',
        ),
        isNull,
      );
      expect(
        ValidacionesRegistro.numeroOperacion(
          rolPideOperacion: false,
          nombreTipoPago: 'Yape',
          numero: '',
        ),
        isNull,
      );
      expect(
        ValidacionesRegistro.numeroOperacionPayload(
          rolPideOperacion: false,
          nombreTipoPago: 'Yape',
          numero: '123',
        ),
        isNull,
      );
    });
  });

  group('Acompañantes, grupo, comprobante y asesor', () {
    test('acompañantes 2x1', () {
      expect(ValidacionesRegistro.acompanantes([], 1), isNull);
      expect(ValidacionesRegistro.acompanantes([null], 1), contains('acompañante'));
      expect(ValidacionesRegistro.acompanantes([1], 1), contains('misma persona'));
      expect(ValidacionesRegistro.acompanantes([5, 5], 1), 'No repitas al mismo acompañante');
      expect(ValidacionesRegistro.acompanantes([5, 6], 1), isNull);
    });

    test('grupo fijo obligatorio y con cupo', () {
      expect(ValidacionesRegistro.grupo(hayGrupos: false, grupoId: null, estado: null), isNull);
      expect(ValidacionesRegistro.grupo(hayGrupos: true, grupoId: null, estado: null), contains('grupo'));
      expect(
        ValidacionesRegistro.grupo(hayGrupos: true, grupoId: 3, estado: const EstadoGrupo(lleno: true)),
        contains('lleno'),
      );
    });

    test('factura exige RUC de 11 y razón social; boleta no', () {
      final c = DatosComprobante();
      expect(ValidacionesRegistro.comprobante(c), isNull);
      c.tipo = '01';
      c.ruc = '2060';
      expect(ValidacionesRegistro.comprobante(c), contains('11 dígitos'));
      c.ruc = '20601234567';
      expect(ValidacionesRegistro.comprobante(c), contains('razón social'));
      c.razonSocial = 'EMPRESA SAC';
      expect(ValidacionesRegistro.comprobante(c), isNull);
      expect(c.aPayload()['tipo_documento'], '01');
    });

    test('asesor de la venta (VendidoPor.vue)', () {
      // Sin CRM y sin cambio: lo decide la regla.
      expect(
        ValidacionesRegistro.asesorVenta(
          usuarioId: 1,
          asesorCrm: null,
          elegido: 1,
          puedeCambiar: false,
          motivo: '',
        ),
        isEmpty,
      );
      // Otro asesor sin CRM: no pide motivo.
      expect(
        ValidacionesRegistro.asesorVenta(
          usuarioId: 1,
          asesorCrm: null,
          elegido: 33,
          puedeCambiar: false,
          motivo: '',
        ),
        {'asesor_usuario_id': 33, 'asesor_motivo': null},
      );
      // Pasar por encima del CRM pide motivo.
      expect(
        ValidacionesRegistro.asesorVenta(
          usuarioId: 1,
          asesorCrm: 27,
          elegido: 1,
          puedeCambiar: true,
          motivo: '',
        ),
        isNull,
      );
      // Sin permiso y con CRM de otro: queda bloqueado (lo del CRM).
      expect(
        ValidacionesRegistro.asesorVenta(
          usuarioId: 1,
          asesorCrm: 27,
          elegido: 1,
          puedeCambiar: false,
          motivo: '',
        ),
        isEmpty,
      );
    });
  });

  group('Respuestas del backend', () {
    test('membresía real de get_activas', () {
      final m = MembresiaVenta.fromJson({
        'id': 1,
        'nombre': '1 mes',
        'duracion': 1,
        'duracion_dias': 0,
        'precio': '89.00',
        'precio_minimo': '80.00',
        'personas_por_pago': 2,
        'disciplina_id': null,
      });
      expect(m.precio, 89);
      expect(m.precioMinimo, 80);
      expect(m.cuposAcompanantes, 1);
      expect(m.esDisciplina, isFalse);
      expect(
        MembresiaVenta.fromJson({'id': 2, 'precio': '10', 'precio_minimo': null})
            .precioMinimo,
        isNull,
      );
    });

    test('cobro: error, con comprobante y sin comprobante', () {
      expect(ResultadoCobro.desde({'error': 'Elige el tipo de pago'}).mensaje, 'Elige el tipo de pago');
      final ok = ResultadoCobro.desde({
        'success': true,
        'datos': [
          {
            'comprobante': {'comprobante_id': 7, 'numero': 'B001-00000012'},
          },
        ],
      });
      expect(ok.exito, isTrue);
      expect(ok.comprobanteNumero, 'B001-00000012');
      final sin = ResultadoCobro.desde({
        'success': true,
        'datos': [
          {'comprobante': {'mensaje': 'Sin serie configurada'}},
        ],
      });
      expect(sin.comprobanteNumero, isEmpty);
      expect(sin.comprobanteMensaje, 'Sin serie configurada');
    });

    test('equipo y capacidades del biométrico', () {
      final e = EquipoBiometrico.fromJson({
        'id': 1631,
        'nombre': 'TORNIQUETE DE ENTRADA',
        'driver': 'zkteco_4370',
        'estado': 1,
        'control_acceso': 1,
        'en_linea': 0,
      });
      expect(e.controlAcceso, isTrue);
      expect(e.enLinea, isFalse);
      final c = CapacidadesDriver.fromJson({'enrolar_remoto': true});
      expect(c.rostro, isTrue, reason: 'el web solo oculta rostro con false explícito');
      expect(CapacidadesDriver.fromJson({'rostro': false}).rostro, isFalse);
    });

    test('grupo fijo: plan, horario', () {
      final g = GrupoClase.fromJson({
        'id': 12,
        'nombre': 'TAEKWONDO',
        'modalidad': 2,
        'membresias': [5],
        'horarios': [
          {'dia_semana': 1, 'hora_inicio': '10:00', 'hora_fin': '11:00'},
          {'dia_semana': 3, 'hora_inicio': '10:00', 'hora_fin': '11:00'},
        ],
      });
      expect(g.incluyePlan(5), isTrue);
      expect(g.incluyePlan(6), isFalse);
      expect(g.textoHorario, 'Lun, Mié 10:00–11:00');
    });
  });

  test('permisos especiales no tienen pase libre de Administrador', () {
    final admin = Permisos.desde('', 1);
    expect(admin.tiene(PermisosMovil.miembrosGestion), isTrue);
    expect(admin.enRol(PermisosEspeciales.cobrarSinCaja), isFalse);
    expect(
      Permisos.desde('cobrar_sin_caja', 5).enRol(PermisosEspeciales.cobrarSinCaja),
      isTrue,
    );
  });

  group('Renovar (lista de Miembros del web)', () {
    Miembro m(int estado, String debe, {int? contrato = 554}) =>
        Miembro.fromJson({
          'id': 6,
          'matricula': '2026-ADE-001',
          'nombre': 'ADELAYDA',
          'estado_membresia': estado,
          'debe': debe,
          'contrato_id': contrato,
          'fecha_fin': '2026-12-12',
        });

    test('vencido o sin membresía y sin deuda: renovar', () {
      expect(m(7, '0.00').puedeRenovar, isTrue);
      expect(m(0, '0.00', contrato: null).puedeRenovar, isTrue);
      expect(m(7, '0.00').puedeContratoFuturo, isFalse);
    });

    test('activo sin deuda: contrato futuro', () {
      final a = m(5, '0.00');
      expect(a.puedeRenovar, isFalse);
      expect(a.puedeContratoFuturo, isTrue);
      expect(a.matricula, '2026-ADE-001');
      expect(a.contratoId, 554);
    });

    test('con deuda no se renueva', () {
      expect(m(6, '40.00').puedeRenovar, isFalse);
      expect(m(6, '40.00').puedeContratoFuturo, isFalse);
      expect(m(7, '40.00').puedeRenovar, isFalse);
    });

    test('contrato futuro debe iniciar después del fin actual', () {
      String? v(String inicio, {String? fin = '2026-12-12'}) =>
          ValidacionesRegistro.pago(
            membresia: _plan,
            tipoPagoId: 2,
            errorOperacion: null,
            montoTotal: 89,
            montoInicial: 89,
            cobrarMatricula: false,
            montoMatricula: 0,
            pagoMatricula: 0,
            fechaInicio: inicio,
            fechaLimitePago: null,
            modoFuturo: true,
            fechaFinActual: fin,
            hoy: '2026-12-10',
          );
      expect(v('2026-12-12'), contains('12/12/2026'));
      expect(v('2026-12-13'), isNull);
      expect(v('2026-12-10', fin: null), isNotNull);
      expect(v('2026-12-11', fin: null), isNull);
    });
  });
}
