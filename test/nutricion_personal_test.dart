import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/editor_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/perfil_metas_socio.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/seguimiento_nutricion_socio.dart';

Alimento _alimento(int id, String nombre, {double kcal = 100, double p = 10}) =>
    Alimento(
      id: id,
      nombre: nombre,
      por100g: {
        'kcal': kcal,
        'proteina': p,
        'carbohidrato': 10,
        'grasa': 2,
        'fibra': 1,
      },
    );

ItemPlan _item(String tiempo, {int? dia, double g = 100, int id = 1}) =>
    ItemPlan(
      dia: dia,
      tiempo: tiempo,
      cantidadG: g,
      alimento: _alimento(id, 'Alimento $id'),
    );

void main() {
  group('Plan por día', () {
    test('pasarAPorDia copia lo común a los 7 días y sus nombres', () {
      final plan = PlanEditable(
        items: [_item('desayuno'), _item('cena', id: 2)],
        config: const ConfigPlan(nombres: {'0|desayuno': 'Avena'}),
      ).pasarAPorDia();
      expect(plan.items.length, 14);
      expect(plan.items.every((i) => i.dia != null), isTrue);
      expect(plan.config.nombres['3|desayuno'], 'Avena');
      expect(plan.config.nombres.containsKey('0|desayuno'), isFalse);
      expect(plan.config.variado, isTrue);
      expect(plan.porDia, isTrue);
    });

    test('pasarATodos usa el día elegido y borra los demás', () {
      final plan = PlanEditable(
        items: [
          _item('desayuno', dia: 1, id: 1),
          _item('desayuno', dia: 2, id: 2),
          _item('almuerzo', id: 3),
        ],
        config: const ConfigPlan(
          nombres: {'2|desayuno': 'Pan', '1|desayuno': 'Avena'},
          preferencias: {'variado': true},
        ),
      ).pasarATodos(2);
      expect(plan.items.map((i) => i.alimento.id), [2, 3]);
      expect(plan.items.every((i) => i.dia == null), isTrue);
      expect(plan.config.nombres, {'0|desayuno': 'Pan'});
      expect(plan.config.variado, isFalse);
      expect(plan.porDia, isFalse);
    });

    test('copiarDia reemplaza el menú de los destinos', () {
      final plan = PlanEditable(
        items: [
          _item('desayuno', dia: 1, id: 1),
          _item('cena', dia: 3, id: 9),
          _item('aperitivo', id: 5),
        ],
        config: const ConfigPlan(
          nombres: {'1|desayuno': 'Avena', '3|cena': 'Viejo'},
        ),
      ).copiarDia(1, [3, 4]);
      final dia3 = itemsDelDia(plan.items, 3);
      expect(dia3.map((i) => i.alimento.id).toSet(), {1, 5});
      expect(itemsDelDia(plan.items, 4).length, 2);
      expect(plan.config.nombres['3|desayuno'], 'Avena');
      expect(plan.config.nombres['4|desayuno'], 'Avena');
      // El comun (aperitivo) se queda una sola vez.
      expect(plan.items.where((i) => i.dia == null).length, 1);
    });

    test('quitarComida quita su horario si ya no queda en ningún día', () {
      var plan = const PlanEditable().agregar(_item('cena', dia: 1));
      expect(plan.config.horarios['cena'], '20:00');
      plan = plan.quitarComida('cena', 1);
      expect(plan.items, isEmpty);
      expect(plan.config.horarios.containsKey('cena'), isFalse);
    });

    test('nombreComida usa el propio o arma uno con los alimentos', () {
      final plan = PlanEditable(
        items: [
          _item('desayuno', id: 1),
          _item('desayuno', id: 2),
          _item('desayuno', id: 3),
        ],
      );
      expect(
        plan.nombreComida('desayuno', null),
        'Alimento 1, Alimento 2 y Alimento 3',
      );
      final conNombre = plan.cambiarNombre('desayuno', null, ' Avena ');
      expect(conNombre.nombreComida('desayuno', 4), 'Avena');
      expect(
        conNombre.cambiarNombre('desayuno', null, '').config.nombres,
        isEmpty,
      );
    });

    test('totalPromedio = común + promedio de los días propios', () {
      final plan = PlanEditable(
        items: [
          _item('desayuno', g: 100), // 100 kcal todos los días
          _item('cena', dia: 1, g: 200), // 200 kcal el lunes
          _item('cena', dia: 2, g: 400), // 400 kcal el martes
        ],
      );
      expect(plan.totalPromedio['kcal'], 100 + 600 / 2);
    });
  });

  group('Guardar', () {
    test('validar: mismos mensajes que el web', () {
      expect(
        const PlanEditable().validar(),
        'Agrega al menos un alimento o genera la dieta',
      );
      expect(
        PlanEditable(items: [_item('cena', g: 0)]).validar(),
        'Revisa las cantidades: deben ser mayores a 0 g',
      );
      expect(
        PlanEditable(items: [_item('cena')]).validar(pideNombre: true),
        'Escribe el nombre del plan',
      );
      expect(
        PlanEditable(nombre: 'X', items: [_item('cena')]).validar(),
        isNull,
      );
    });

    test('aPayload manda día, config y metas como espera el backend', () {
      final p = PlanEditable(
        nombre: ' Mi plan ',
        objetivo: 'perder',
        duracionSemanas: 4,
        fechaInicio: '2026-12-01',
        kcalObjetivo: 1800,
        items: [_item('almuerzo', dia: 2, g: 150, id: 7)],
        config: const ConfigPlan(
          horarios: {'almuerzo': '13:30'},
          metas: {'kcal': 1800},
        ),
      ).aPayload();
      expect(p['nombre'], 'Mi plan');
      expect(p['items'], [
        {'dia': 2, 'tiempo': 'almuerzo', 'alimento_id': 7, 'cantidad_g': 150.0},
      ]);
      expect((p['config'] as Map)['metas'], {'kcal': 1800.0});
      expect(p['fecha_inicio'], '2026-12-01');
      expect(
        PlanEditable(items: [_item('cena')])
            .aPayload(conFechaInicio: false)
            .containsKey('fecha_inicio'),
        isFalse,
      );
    });

    test('ConfigPlan.desdeJson acepta arreglos vacíos de PHP', () {
      final c = ConfigPlan.desdeJson({
        'horarios': [],
        'nombres': {'1|cena': 'Pollo'},
        'metas': {'kcal': '1900', 'grasa': 0},
      });
      expect(c.horarios, isEmpty);
      expect(c.nombres['1|cena'], 'Pollo');
      expect(c.metas, {'kcal': 1900.0});
    });

    test('conGenerada pone nombre, objetivo y kcal y conserva las metas', () {
      final g = DietaGenerada.desdeJson({
        'objetivo': 'perder',
        'metas': {'kcal': 1880, 'proteina': 144},
        'items': [
          {
            'dia': 1,
            'tiempo': 'desayuno',
            'cantidad_g': 30,
            'alimento': {'id': 13, 'nombre': 'Pan integral'},
          },
        ],
        'config': {
          'horarios': {'desayuno': '07:00'},
          'preferencias': {'variado': true},
        },
      });
      final p = const PlanEditable(config: ConfigPlan(metas: {'kcal': 2000}))
          .conGenerada(g);
      expect(p.nombre, 'Bajar de peso 1880 kcal');
      expect(p.objetivo, 'perder');
      expect(p.kcalObjetivo, 1880);
      expect(p.duracionSemanas, 4);
      expect(p.items.single.dia, 1);
      expect(p.config.metas, {'kcal': 2000.0});
      expect(p.porDia, isTrue);
    });
  });

  group('Metas', () {
    test('evaluarMeta usa la tolerancia del editor web', () {
      expect(evaluarMeta('kcal', 1850, 2000).tono, TonoMeta.ok);
      expect(evaluarMeta('kcal', 1700, 2000).texto, 'Faltan 300 kcal');
      expect(evaluarMeta('kcal', 2300, 2000).tono, TonoMeta.pasa);
      // Proteína: pasarse no es malo.
      expect(evaluarMeta('proteina', 300, 120).tono, TonoMeta.ok);
      expect(evaluarMeta('grasa', 10, 0).tono, TonoMeta.sinMeta);
    });

    test('sugerirMetas = calcularMetas del backend', () {
      final m = sugerirMetas(
        peso: 72.5,
        alturaCm: 168,
        edad: 19,
        actividad: 3,
        objetivo: 'perder',
      )!;
      // El backend devolvió 1986 kcal y 145 g de proteína para este socio.
      expect(m['kcal']!.cantidad, 1986);
      expect(m['proteina']!.cantidad, 145);
      expect(m['proteina']!.regla, 'minimo');
      expect(m['sodio']!.cantidad, 2000);
      expect(sugerirMetas(peso: 70), isNull);
    });

    test('metasPerfil = metas del generador (1880 kcal del backend)', () {
      final m = metasPerfil(
        'perder',
        peso: 72,
        alturaCm: 168,
        edad: 19,
        sexo: 'F',
        actividad: 3,
      );
      expect(m.kcal, 1880);
      expect(m.proteina, 144);
      expect(m.calculado, isTrue);
      expect(metasPerfil('masa').kcal, 2500);
      expect(metasPerfil('masa', kcalManual: 2100).kcal, 2100);
    });

    test('objetivoPorPeso y validarPerfilSocio', () {
      expect(objetivoPorPeso(80, 70), 'perder');
      expect(objetivoPorPeso(60, 66), 'ganar');
      expect(objetivoPorPeso(70, 70.5), 'mantener');
      expect(validarPerfilSocio(peso: 70, alturaCm: 170), isEmpty);
      expect(
        validarPerfilSocio(peso: 10, alturaCm: 170).single,
        contains('peso'),
      );
      expect(
        validarPerfilSocio(peso: 70, alturaCm: 170, pesoObjetivo: 400),
        hasLength(1),
      );
    });

    test('repartoMacros suma 100', () {
      final r = repartoMacros({
        'proteina': 150,
        'carbohidrato': 200,
        'grasa': 60,
      });
      expect(r.proteina + r.carbohidrato + r.grasa, 100);
      expect(repartoMacros({}).proteina, 0);
    });
  });

  group('Clientes y seguimiento', () {
    final hoy = DateTime(2026, 12, 10);

    test('filtros de la lista de clientes', () {
      final s = SocioNutricion.desdeJson({
        'miembro_id': 21,
        'nombre': 'ANA',
        'objetivo': 'ganar',
        'plan_nombre': null,
        'ultimo_registro': '2026-12-05',
        'proxima_evaluacion': '2026-12-15',
      });
      expect(FiltroSocios.sinPlan.cumple(s, hoy), isTrue);
      expect(FiltroSocios.conPlan.cumple(s, hoy), isFalse);
      expect(FiltroSocios.sinRegistrar.cumple(s, hoy), isTrue);
      expect(FiltroSocios.evaluacion.cumple(s, hoy), isTrue);
      expect(s.textoRegistro(hoy), 'Hace 5 días');
      expect(s.objetivoPlan?.valor, 'masa');
      expect(
        SocioNutricion.desdeJson({'miembro_id': 1, 'nombre': 'X'})
            .textoRegistro(hoy),
        'Nunca registró',
      );
    });

    test('progreso hacia el peso objetivo', () {
      final h = [
        EvaluacionNutricion.desdeJson({
          'id': 1,
          'fecha': '2026-10-01',
          'peso': 80,
        }),
        EvaluacionNutricion.desdeJson({
          'id': 2,
          'fecha': '2026-11-01',
          'peso': 76,
        }),
      ];
      final p = ProgresoPeso.de(h, 76, 70)!;
      expect(p.porcentaje, 40);
      expect(p.cambio, -4);
      expect(p.haciaMeta, isTrue);
      expect(ProgresoPeso.de(h, 82, 70)!.haciaMeta, isFalse);
      expect(ProgresoPeso.de(h, 76, null), isNull);
    });

    test('WhatsApp: teléfono y menú del día', () {
      expect(telefonoWhatsApp('939 808 378'), '51939808378');
      expect(telefonoWhatsApp('123'), isNull);
      final texto =
          PlanEditable(
            nombre: 'Mi plan',
            notas: 'Agua',
            items: [_item('desayuno', dia: 3), _item('cena', dia: 4)],
            config: const ConfigPlan(nombres: {'3|desayuno': 'Avena'}),
          ).mensajeWhatsApp(
            nombreSocio: 'JOSIE VALDERRAMA',
            gimnasio: 'GYM',
            dia: 3,
          );
      expect(texto, startsWith('Hola Josie, te escribimos de GYM.'));
      expect(texto, contains('*07:00 Desayuno* (100 kcal) — Avena'));
      expect(texto, isNot(contains('Cena')));
      expect(texto, contains('📝 Agua'));
    });
  });

  group('Pantallas', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('editor por día con comidas y metas', (tester) async {
      var plan = PlanEditable(
        items: [
          for (var d = 1; d <= 7; d++) ...[
            _item('desayuno', dia: d, id: 1),
            _item('media_manana', dia: d, id: 2),
            _item('almuerzo', dia: d, id: 3, g: 250),
          ],
        ],
        config: const ConfigPlan(
          nombres: {'1|desayuno': 'Avena con plátano y proteína en polvo'},
        ),
      );
      await _dibujar(
        tester,
        StatefulBuilder(
          builder: (_, set) => EditorPlanNutricion(
            plan: plan,
            metasPerfil: const {'kcal': 1986, 'proteina': 145},
            onCambio: (p) => set(() => plan = p),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Menú por día'), findsOneWidget);
      expect(find.textContaining('MEDIA MAÑANA'), findsWidgets);
      // Cambiar de día.
      await tester.tap(find.text('Dom'));
      await tester.pump();
      expect(find.text('Total del domingo'), findsOneWidget);
      // Agregar una comida libre.
      await tester.tap(find.text('Cena').last);
      await tester.pump();
      expect(plan.config.horarios['cena'], '20:00');
      expect(tester.takeException(), isNull);
    });

    testWidgets('seguimiento con controles y progreso', (tester) async {
      await _dibujar(
        tester,
        SeguimientoNutricionSocio(
          resumen: _resumenDemo(),
          gestiona: true,
          onCambio: () async {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Controles'), findsOneWidget);
      expect(find.text('Desde la app', findRichText: true), findsNothing);
      expect(find.textContaining('% del objetivo'), findsOneWidget);
    });

    testWidgets('perfil y metas sugiere al cambiar el peso', (tester) async {
      await _dibujar(
        tester,
        PerfilMetasSocio(
          resumen: _resumenDemo(),
          gestiona: true,
          onGuardado: () async {},
        ),
      );
      expect(tester.takeException(), isNull);
      // Las filas sin meta guardada muestran ya la sugerida.
      expect(find.text('Sugerida'), findsWidgets);
      // Peso objetivo menor → objetivo "Bajar de peso".
      await tester.enterText(
        find.widgetWithText(TextField, 'Peso objetivo'),
        '80',
      );
      await tester.pump();
      expect(find.text('Ganar masa muscular'), findsOneWidget);
    });
  });
}

// ---- Pantallas: que se dibujen sin desbordes en un teléfono -----------------

ResumenNutricion _resumenDemo() => ResumenNutricion.desdeJson({
  'desde': '2026-12-01',
  'hasta': '2026-12-10',
  'perfil': {
    'miembro_id': 21,
    'nombre': 'JOSIE GRACE KIMBERLY VALDERRAMA CRUZ',
    'codigo': '70700149',
    'telefono': '939808378',
    'edad': 19,
    'altura_cm': 168,
    'objetivo': 'perder',
    'actividad': 3,
    'peso': 72.5,
    'imc': 25.7,
    'peso_objetivo': 65,
    'proxima_evaluacion': '2026-12-20',
  },
  'metas': [
    {'clave': 'kcal', 'cantidad': 1986, 'regla': 'rango', 'origen': 'auto'},
    {'clave': 'proteina', 'cantidad': 145, 'regla': 'minimo', 'origen': 'auto'},
  ],
  'plan': null,
  'consumos': [],
  'dias': [],
  'racha': {'actual': 1, 'mejor': 5},
  'evaluaciones': [
    {
      'id': 2,
      'origen': 'control',
      'fecha': '2026-12-01',
      'peso': 72.5,
      'grasa_pct': 28,
    },
    {'id': 1, 'origen': 'app', 'fecha': '2026-10-01', 'peso': 75},
  ],
});

Future<void> _dibujar(WidgetTester tester, Widget hijo) async {
  tester.view.physicalSize = const Size(1080, 12000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: hijo,
        ),
      ),
    ),
  );
  await tester.pump();
}
