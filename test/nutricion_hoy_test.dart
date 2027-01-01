import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion_hoy.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/tarjeta_nutricion_hoy.dart';

void main() {
  const pollo = Alimento(
    id: 1,
    nombre: 'Pechuga de pollo a la plancha',
    por100g: {'kcal': 165, 'proteina': 31},
  );
  // Miércoles.
  DateTime a(int h, [int m = 0]) => DateTime(2026, 12, 30, h, m);
  ItemPlan item(int id, String t, {int? dia}) =>
      ItemPlan(id: id, dia: dia, tiempo: t, cantidadG: 200, alimento: pollo);
  Consumo comio(String t, [int? id]) => Consumo(
    uid: '$t$id',
    fecha: '2026-12-30',
    tiempo: t,
    cantidadG: 200,
    planItemId: id,
    alimento: pollo,
  );
  final tres = [item(1, 'desayuno'), item(2, 'almuerzo'), item(3, 'cena')];
  const metas = [
    MetaNutricion(clave: 'kcal', cantidad: 2000, regla: 'rango', origen: 'auto'),
    MetaNutricion(
      clave: 'proteina',
      cantidad: 150,
      regla: 'minimo',
      origen: 'auto',
    ),
  ];

  NutricionHoy hoy(
    DateTime ahora, {
    List<ItemPlan>? items,
    List<Consumo> comido = const [],
    List<MetaNutricion> metas = metas,
    Map<String, dynamic> config = const {},
  }) => NutricionHoy(
    ResumenNutricion(
      desde: '2026-12-30',
      hasta: '2026-12-30',
      perfil: const PerfilNutricion(
        miembroId: 1,
        nombre: 'Socio',
        objetivo: 'ganar',
      ),
      metas: metas,
      plan: items == null
          ? null
          : PlanNutricion(nombre: 'Plan', items: items, config: config),
      consumos: comido,
      dias: const [],
      racha: const RachaNutricion(),
    ),
    ahora,
  );

  test('toca la comida de la hora', () {
    expect(hoy(a(6), items: tres).toca!.tiempo.clave, 'desayuno');
    expect(hoy(a(9, 30), items: tres).toca!.tiempo.clave, 'desayuno');
    expect(hoy(a(9, 31), items: tres).toca!.tiempo.clave, 'almuerzo');
    expect(hoy(a(18), items: tres).toca!.tiempo.clave, 'cena');
    expect(hoy(a(23, 50), items: tres).toca!.tiempo.clave, 'cena');
  });

  test('lo ya comido pasa a la siguiente', () {
    expect(
      hoy(a(8), items: tres, comido: [comio('desayuno', 1)]).toca!.tiempo.clave,
      'almuerzo',
    );
    // Almorzó otra cosa: no se le insiste con el almuerzo del plan.
    expect(
      hoy(a(13), items: tres, comido: [comio('almuerzo')]).toca!.tiempo.clave,
      'cena',
    );
    final todo = hoy(
      a(21),
      items: tres,
      comido: [comio('desayuno', 1), comio('almuerzo', 2), comio('cena', 3)],
    );
    expect(todo.toca, isNull);
    expect(todo.planCompleto, isTrue);
  });

  test('solo el día de hoy, con la hora y el nombre del entrenador', () {
    final h = hoy(
      a(12),
      items: [item(1, 'almuerzo', dia: 1), item(2, 'almuerzo', dia: 3)],
      config: {
        'horarios': {'almuerzo': '12:15'},
        'nombres': {'0|almuerzo': 'Lomo', '3|almuerzo': 'Ají de gallina'},
      },
    );
    expect(h.toca!.pendientes.single.id, 2);
    expect(h.toca!.hora, '12:15');
    expect(h.toca!.nombre, 'Almuerzo: Ají de gallina');
    expect(h.toca!.aporte['proteina'], closeTo(62, 0.01));
  });

  testWidgets('se ve qué toca y cuánto falta, sin desbordarse', (t) async {
    t.view.physicalSize = const Size(320 * 3, 900 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    var plan = 0, nutricion = 0;
    Future<void> dibujar(NutricionHoy h) => t.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TarjetaNutricionHoy(
                  hoy: h,
                  onPlan: () => plan++,
                  onNutricion: () => nutricion++,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await dibujar(
      hoy(a(13), items: tres, comido: [comio('desayuno', 1)]),
    );
    expect(find.text('Almuerzo'), findsOneWidget);
    expect(find.text('TE TOCA · 13:30'), findsOneWidget);
    expect(find.text('Tu objetivo: ganar masa muscular'), findsOneWidget);
    expect(find.textContaining('Faltan 1670 kcal'), findsOneWidget);
    expect(find.textContaining('Faltan 88 g'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('Almuerzo'));
    expect(plan, 1);

    await dibujar(hoy(a(13), metas: const []));
    expect(find.text('Registra lo que comes'), findsOneWidget);
    expect(find.textContaining('Agrega tu altura y peso'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.textContaining('Agrega tu altura'));
    expect(nutricion, 1);
  });
}
