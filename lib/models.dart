import 'dart:math';

import 'l10n.dart';

String newId([int length = 16]) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(length, (_) => chars[r.nextInt(chars.length)]).join();
}

enum RecipeCategory { aperitivi, antipasti, primi, secondi, contorni, dolci, liquori, conserve, menu }

RecipeCategory categoryFrom(String? s) => RecipeCategory.values.asNameMap()[s] ?? RecipeCategory.primi;

String categoryLabel(RecipeCategory c) => tr('cat.${c.name}');

enum Difficulty { veryEasy, easy, medium, hard }

Difficulty difficultyFrom(String? s) => Difficulty.values.asNameMap()[s] ?? Difficulty.easy;

String difficultyLabel(Difficulty d) => tr('diff.${d.name}');

enum Cost { veryLow, low, medium, high }

Cost costFrom(String? s) => Cost.values.asNameMap()[s] ?? Cost.low;

String costLabel(Cost c) => tr('cost.${c.name}');

// Lettura tollerante dei JSON (file locali, backup, documenti Firestore scritti da altri): un campo del
// tipo sbagliato diventa il valore predefinito invece di far fallire tutto.

/// Elenco JSON come testi (vuoto se manca o non è un elenco).
List<String> _strings(Object? l) => l is List ? [for (final e in l) if (e != null) e.toString()] : <String>[];

/// Elenco JSON di oggetti (vuoto se manca; gli elementi che non sono oggetti si saltano).
List<Map<String, dynamic>> _maps(Object? l) =>
    l is List ? [for (final e in l) if (e is Map) Map<String, dynamic>.from(e)] : <Map<String, dynamic>>[];

String _str(Object? v, [String fallback = '']) => v is String ? v : (v is num || v is bool ? '$v' : fallback);

String? _optStr(Object? v) => v is String ? v : (v is num ? '$v' : null);

int _int(Object? v) => v is num && v.isFinite ? v.toInt() : (v is String ? int.tryParse(v.trim()) ?? 0 : 0);

String fmtMinutes(int m) {
  if (m <= 0) return '—';
  if (m < 60) return tr('time.min', {'n': m});
  final h = m ~/ 60;
  final r = m % 60;
  return r == 0 ? tr('time.h', {'n': h}) : tr('time.hmin', {'h': h, 'm': r});
}

class Ingredient {
  String name;
  String amount;

  Ingredient({this.name = '', this.amount = ''});

  bool get isEmpty => name.trim().isEmpty && amount.trim().isEmpty;

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};

  factory Ingredient.fromJson(Map<String, dynamic> j) => Ingredient(
        name: _str(j['name']),
        amount: _str(j['amount']),
      );
}

class RecipeStep {
  String id;
  String text;

  /// Id delle foto del passaggio (file locali in `foto/` e documenti in `books/{id}/photos`).
  List<String> photos;

  RecipeStep({String? id, this.text = '', List<String>? photos})
      : id = id ?? newId(8),
        photos = photos ?? [];

  bool get isEmpty => text.trim().isEmpty && photos.isEmpty;

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'photos': photos};

  factory RecipeStep.fromJson(Map<String, dynamic> j) => RecipeStep(
        id: _optStr(j['id']),
        text: _str(j['text']),
        photos: _strings(j['photos']),
      );
}

/// Una portata di un menù: una ricetta ([id], con il titolo di quando è stata scelta, che serve se la
/// ricetta non si vede più, per esempio è nel ricettario personale di un altro) oppure solo un nome.
class MenuCourse {
  final String? id;
  final String title;

  const MenuCourse({this.id, this.title = ''});

  /// Chiave per chi prepara la portata (id della ricetta, o "~nome" per un piatto scritto a mano).
  String get key => id ?? '~$title';

  /// Titolo da mostrare: quello della ricetta se c'è ancora, altrimenti quello salvato.
  String titleWith(Recipe? r) => r != null ? r.displayTitle : (title.isEmpty ? tr('plan.gone') : title);

  Map<String, dynamic> toJson() => {if (id != null) 'id': id, 'title': title};

  static MenuCourse? fromJson(Map<String, dynamic> j) {
    final id = _optStr(j['id']);
    final t = _str(j['title']).trim();
    if ((id == null || id.isEmpty) && t.isEmpty) return null;
    return MenuCourse(id: id == null || id.isEmpty ? null : id, title: t.length > 120 ? t.substring(0, 120) : t);
  }
}

class Recipe {
  String id;
  RecipeCategory category;
  String title;
  String intro;

  String? coverPhoto;
  Difficulty difficulty;
  Cost cost;
  int prepMinutes;
  int cookMinutes;
  int servings;
  List<Ingredient> ingredients;
  List<RecipeStep> steps;
  String tips;

  /// Per i "Menù completi": le portate, ognuna una ricetta del ricettario o solo il nome di un piatto.
  List<MenuCourse> menuCourses;

  /// Id delle ricette del menù (le portate scritte solo a nome non ci sono).
  List<String> get courses => [for (final c in menuCourses) if (c.id != null) c.id!];

  set courses(List<String> ids) => menuCourses = [for (final id in ids) if (id.isNotEmpty) MenuCourse(id: id)];

  int updatedAt;
  String updatedBy;
  String updatedByUid;
  String createdBy;
  String createdByName;
  int createdAt;
  bool deleted;

  String? bookId;

  Recipe({
    String? id,
    this.category = RecipeCategory.primi,
    this.title = '',
    this.intro = '',
    this.coverPhoto,
    this.difficulty = Difficulty.easy,
    this.cost = Cost.low,
    this.prepMinutes = 0,
    this.cookMinutes = 0,
    this.servings = 4,
    List<Ingredient>? ingredients,
    List<RecipeStep>? steps,
    this.tips = '',
    List<MenuCourse>? menuCourses,
    List<String>? courses,
    int? updatedAt,
    this.updatedBy = '',
    this.updatedByUid = '',
    this.createdBy = '',
    this.createdByName = '',
    this.createdAt = 0,
    this.deleted = false,
    this.bookId,
  })  : id = id ?? newId(),
        ingredients = ingredients ?? [],
        steps = steps ?? [],
        menuCourses = menuCourses ?? [for (final id in courses ?? const <String>[]) if (id.isNotEmpty) MenuCourse(id: id)],
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  String get displayTitle => title.trim().isEmpty ? tr('recipe.untitled') : title.trim();

  int get totalMinutes => prepMinutes + cookMinutes;

  /// Tutte le foto usate dalla ricetta (copertina e passaggi).
  Set<String> get photoIds => {
        if (coverPhoto != null && coverPhoto!.isNotEmpty) coverPhoto!,
        for (final s in steps) ...s.photos,
      };

  /// Prima foto disponibile, per le anteprime.
  String? get thumbnail {
    if (coverPhoto != null && coverPhoto!.isNotEmpty) return coverPhoto;
    for (final s in steps.reversed) {
      if (s.photos.isNotEmpty) return s.photos.last;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category.name,
        'title': title,
        'intro': intro,
        'cover': coverPhoto,
        'difficulty': difficulty.name,
        'cost': cost.name,
        'prep': prepMinutes,
        'cook': cookMinutes,
        'servings': servings,
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
        'steps': steps.map((s) => s.toJson()).toList(),
        'tips': tips,
        // "courses" (solo id) resta per le versioni precedenti dell'app; "menu" ha anche i nomi.
        'courses': courses,
        'menu': [for (final c in menuCourses) c.toJson()],
        'updatedAt': updatedAt,
        'updatedBy': updatedBy,
        'updatedByUid': updatedByUid,
        'createdBy': createdBy,
        'createdByName': createdByName,
        'createdAt': createdAt,
        'deleted': deleted,
        'bookId': bookId,
      };

  factory Recipe.fromJson(Map<String, dynamic> j) => Recipe(
        id: _optStr(j['id']),
        category: categoryFrom(_optStr(j['category'])),
        title: _str(j['title']),
        intro: _str(j['intro']),
        coverPhoto: _optStr(j['cover']),
        difficulty: difficultyFrom(_optStr(j['difficulty'])),
        cost: costFrom(_optStr(j['cost'])),
        prepMinutes: _int(j['prep']),
        cookMinutes: _int(j['cook']),
        servings: _int(j['servings']),
        ingredients: _maps(j['ingredients']).map(Ingredient.fromJson).toList(),
        steps: _maps(j['steps']).map(RecipeStep.fromJson).toList(),
        tips: _str(j['tips']),
        menuCourses: j['menu'] is List
            ? _maps(j['menu']).map(MenuCourse.fromJson).whereType<MenuCourse>().toList()
            : [for (final id in _strings(j['courses'])) if (id.isNotEmpty) MenuCourse(id: id)],
        updatedAt: _int(j['updatedAt']),
        updatedBy: _str(j['updatedBy']),
        updatedByUid: _str(j['updatedByUid']),
        createdBy: _str(j['createdBy']),
        createdByName: _str(j['createdByName']),
        createdAt: _int(j['createdAt']),
        deleted: j['deleted'] == true,
        bookId: _optStr(j['bookId']),
      );

  Recipe copy() => Recipe.fromJson(toJson());

  /// Lapide della ricetta eliminata: restano solo i dati che servono alla sincronizzazione.
  Recipe tombstone({required int at, required String by, required String byUid}) => Recipe(
        id: id,
        category: category,
        title: title,
        createdBy: createdBy,
        createdByName: createdByName,
        createdAt: createdAt,
        updatedAt: at,
        updatedBy: by,
        updatedByUid: byUid,
        deleted: true,
        bookId: bookId,
      );

  /// Testo usato dalla ricerca.
  String get searchText => foldForSearch([
        title,
        intro,
        tips,
        ...ingredients.map((i) => i.name),
      ].join(' '));

  /// Tutte le parole cercate compaiono (in qualunque ordine), senza badare ad accenti e maiuscole:
  /// «torta mele» trova «Torta di mele», «tiramisu» trova «Tiramisù».
  bool matchesSearch(String query) {
    final words = foldForSearch(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final text = searchText;
    return words.every(text.contains);
  }
}

const Map<String, String> _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', 'ñ': 'n', 'ß': 'ss', 'œ': 'oe', 'æ': 'ae',
};

/// Testo per la ricerca: minuscolo, senza accenti, spazi semplici.
String foldForSearch(String s) {
  final low = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in low.split('')) {
    b.write(_accents[ch] ?? ch);
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ');
}

enum GroupRole { admin, editor, viewer }

String groupRoleLabel(GroupRole r) => tr('role.${r.name}');

class FamilyGroup {
  final String id;
  String name;
  String ownerUid;

  Map<String, String> members;

  Set<String> admins;

  Set<String> viewers;

  FamilyGroup({
    required this.id,
    required this.name,
    this.ownerUid = '',
    Map<String, String>? members,
    Set<String>? admins,
    Set<String>? viewers,
  })  : members = members ?? {},
        admins = admins ?? {},
        viewers = viewers ?? {};

  GroupRole roleOf(String? uid) {
    if (uid == null) return GroupRole.viewer;
    // Chi è in sola lettura non è amministratore, anche se un vecchio ruolo è rimasto in `admins`
    // (es. tolto dal gruppo e rientrato con il codice invito).
    if (uid == ownerUid) return GroupRole.admin;
    if (viewers.contains(uid)) return GroupRole.viewer;
    if (admins.contains(uid)) return GroupRole.admin;
    return GroupRole.editor;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'ownerUid': ownerUid,
        'members': members,
        'admins': admins.toList(),
        'viewers': viewers.toList(),
      };

  factory FamilyGroup.fromJson(Map<String, dynamic> j) => FamilyGroup(
        id: j['id'] as String, // senza id è un errore: meglio nessun gruppo che un gruppo fantasma
        name: _optStr(j['name']) ?? tr('family.defaultName'),
        ownerUid: _str(j['ownerUid']),
        members: j['members'] is Map
            ? {for (final e in (j['members'] as Map).entries) '${e.key}': '${e.value}'}
            : <String, String>{},
        admins: _strings(j['admins']).toSet(),
        viewers: _strings(j['viewers']).toSet(),
      );

  /// Costruisce il gruppo dal documento Firestore `books/{id}`.
  factory FamilyGroup.fromDoc(String id, Map<String, dynamic> data) {
    final emails = data['memberEmails'] is Map ? data['memberEmails'] as Map : const {};
    final members = <String, String>{};
    for (final uid in _strings(data['members'])) {
      members[uid] = (emails[uid] ?? uid).toString();
    }
    return FamilyGroup(
      id: id,
      name: (_optStr(data['name'])) ?? tr('family.defaultName'),
      ownerUid: (_optStr(data['ownerUid'])) ?? '',
      members: members,
      admins: _strings(data['admins']).toSet(),
      viewers: _strings(data['viewers']).toSet(),
    );
  }
}

/// Pasti della giornata, in ordine. Pranzo e cena ci sono sempre; gli altri quattro si aggiungono a scelta
/// (così la settimana ha al massimo 6 pasti al giorno, anche nel PDF e nel file Excel).
enum Meal { colazione, spuntino, pranzo, merenda, cena, dopocena }

const Set<Meal> baseMeals = {Meal.pranzo, Meal.cena};

Meal? mealFrom(String? s) => Meal.values.asNameMap()[s];

String mealLabel(Meal m) => tr('meal.${m.name}');

/// Una ricetta in un pasto, con le porzioni da preparare.
class PlanEntry {
  String recipeId;
  int servings;

  /// Chi prepara cosa: id della ricetta (o, per un menù, di una sua portata) → nome della persona.
  /// Serve a dividere un menù tra più persone, ognuna con la sua lista della spesa.
  Map<String, String> cooks;

  PlanEntry({required this.recipeId, this.servings = 2, Map<String, String>? cooks}) : cooks = cooks ?? {};

  /// Nome di chi prepara [id] ('' se nessuno).
  String cookOf(String id) => cooks[id] ?? '';

  void setCook(String id, String name) {
    final n = name.trim();
    n.isEmpty ? cooks.remove(id) : cooks[id] = n.length > 40 ? n.substring(0, 40) : n;
  }

  Map<String, dynamic> toJson() => {
        'recipe': recipeId,
        'servings': servings,
        if (cooks.isNotEmpty) 'cooks': cooks,
      };

  static PlanEntry? fromJson(Map<String, dynamic> j) {
    final id = _optStr(j['recipe']);
    if (id == null || id.isEmpty) return null;
    final n = _int(j['servings']);
    final e = PlanEntry(recipeId: id, servings: n < 1 ? 1 : (n > 99 ? 99 : n));
    final c = j['cooks'];
    if (c is Map) {
      for (final kv in c.entries.take(50)) {
        if (kv.key is String && kv.value is String) e.setCook(kv.key as String, kv.value as String);
      }
    }
    return e;
  }
}

/// Giorno nel formato del piano: "2026-11-30".
String planDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Lunedì della settimana di [d] (a mezzanotte).
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

/// Pianificazione dei pasti: per giorno e pasto, le ricette con le porzioni.
class MealPlan {
  /// Pasti in più rispetto a pranzo e cena (colazione e spuntini) mostrati nel piano.
  Set<Meal> extraMeals;

  /// giorno ("2026-11-30") → pasto → ricette.
  Map<String, Map<Meal, List<PlanEntry>>> days;

  /// Settimane (il loro lunedì, "2026-11-30") usate per la prova gratuita, senza Pro.
  Set<String> trialWeeks;

  /// Menù degli eventi (salvati insieme alla pianificazione: stesso file e stessi backup).
  List<MenuEvent> events;

  /// Menù creati su questo telefono (id), anche se poi eliminati: senza Pro se ne creano al massimo 3.
  Set<String> eventsMade = {};

  MealPlan({Set<Meal>? extraMeals, Map<String, Map<Meal, List<PlanEntry>>>? days, Set<String>? trialWeeks, List<MenuEvent>? events})
      : extraMeals = extraMeals ?? {},
        days = days ?? {},
        trialWeeks = trialWeeks ?? {},
        events = events ?? [];

  /// Pasti mostrati, in ordine.
  List<Meal> get meals => [for (final m in Meal.values) if (baseMeals.contains(m) || extraMeals.contains(m)) m];

  List<PlanEntry> entries(String day, Meal meal) => days[day]?[meal] ?? const [];

  void add(String day, Meal meal, PlanEntry e) => ((days[day] ??= {})[meal] ??= []).add(e);

  void remove(String day, Meal meal, int index) {
    final l = days[day]?[meal];
    if (l == null || index < 0 || index >= l.length) return;
    l.removeAt(index);
    if (l.isEmpty) days[day]!.remove(meal);
    if (days[day]!.isEmpty) days.remove(day);
  }

  /// Tutte le voci dei giorni da [from] (compreso) per [count] giorni, con giorno e pasto.
  List<({String day, Meal meal, PlanEntry entry})> range(DateTime from, int count) => [
        for (var i = 0; i < count; i++)
          for (final m in Meal.values)
            for (final e in entries(planDay(from.add(Duration(days: i))), m)) (day: planDay(from.add(Duration(days: i))), meal: m, entry: e),
      ];

  /// Nomi di chi prepara, usati in tutto il piano (per proporli di nuovo), in ordine alfabetico.
  List<String> get cooks {
    final s = <String>{
      for (final d in days.values)
        for (final l in d.values)
          for (final e in l) ...e.cooks.values,
    };
    return s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Map<String, dynamic> toJson() => {
        'extra': [for (final m in extraMeals) m.name],
        'trial': trialWeeks.toList(),
        if (events.isNotEmpty) 'events': [for (final e in events) e.toJson()],
        if (eventsMade.isNotEmpty) 'eventsMade': eventsMade.toList(),
        'days': {
          for (final d in days.entries)
            d.key: {for (final m in d.value.entries) m.key.name: [for (final e in m.value) e.toJson()]},
        },
      };

  factory MealPlan.fromJson(Object? v) {
    final p = MealPlan();
    if (v is! Map) return p;
    for (final m in _strings(v['extra'])) {
      final meal = mealFrom(m);
      if (meal != null && !baseMeals.contains(meal)) p.extraMeals.add(meal);
    }
    p.trialWeeks.addAll(_strings(v['trial']).take(10));
    p.events.addAll(_maps(v['events']).take(500).map(MenuEvent.fromJson).whereType<MenuEvent>());
    p.eventsMade.addAll(_strings(v['eventsMade']).take(1000));
    final days = v['days'];
    if (days is Map) {
      for (final d in days.entries) {
        if (d.key is! String || d.value is! Map) continue;
        for (final m in (d.value as Map).entries) {
          final meal = mealFrom('${m.key}');
          if (meal == null) continue;
          for (final e in _maps(m.value)) {
            final entry = PlanEntry.fromJson(e);
            if (entry != null) p.add(d.key as String, meal, entry);
          }
        }
      }
    }
    return p;
  }
}

/// Un piatto del menù di un evento: una ricetta dell'app ([recipeId]) o solo un nome, e chi lo prepara.
/// Di una ricetta si tiene una copia (categoria, dosi e ingredienti): chi riceve il menù (gruppo o QR) e
/// non ha la ricetta fa comunque la lista della spesa.
/// Un commensale di un menù: nome e se ha confermato.
class EventGuest {
  String name;
  bool confirmed;
  EventGuest(this.name, {this.confirmed = false});

  Map<String, dynamic> toJson() => {'name': name, if (confirmed) 'ok': true};

  /// Accetta anche il solo nome (prime prove).
  static EventGuest? fromJson(Object? j) {
    final name = (j is Map ? _str(j['name']) : (j is String ? j : '')).trim();
    if (name.isEmpty) return null;
    return EventGuest(name, confirmed: j is Map && j['ok'] == true);
  }
}

class EventDish {
  String? recipeId;

  /// Titolo scritto (o quello della ricetta quando è stata scelta: serve se la ricetta non c'è più).
  String title;

  /// Chi lo prepara ('' = nessuno).
  String cook;

  RecipeCategory? category;
  int servings;
  List<Ingredient> ingredients;

  EventDish({this.recipeId, this.title = '', this.cook = '', this.category, this.servings = 0, List<Ingredient>? ingredients})
      : ingredients = ingredients ?? [];

  /// Copia i dati della ricetta (titolo, categoria, dosi e ingredienti).
  void copyFrom(Recipe r) {
    recipeId = r.id;
    title = r.displayTitle;
    category = r.category;
    servings = r.servings;
    ingredients = [for (final i in r.ingredients) if (!i.isEmpty) Ingredient(name: i.name, amount: i.amount)];
  }

  /// La ricetta per la spesa: quella dell'app se c'è, altrimenti la copia salvata nel piatto.
  Recipe? recipeWith(Recipe? Function(String id) byId) {
    final id = recipeId;
    if (id == null) return null;
    final r = byId(id);
    if (r != null) return r;
    if (ingredients.isEmpty) return null;
    return Recipe(id: id, title: title, category: category ?? RecipeCategory.primi, servings: servings, ingredients: ingredients);
  }

  Map<String, dynamic> toJson({bool withIngredients = true}) => {
        if (recipeId != null) 'recipe': recipeId,
        'title': title,
        if (cook.isNotEmpty) 'cook': cook,
        if (category != null) 'category': category!.name,
        if (servings > 0) 'servings': servings,
        if (withIngredients && ingredients.isNotEmpty) 'ingredients': [for (final i in ingredients) i.toJson()],
      };

  static EventDish? fromJson(Map<String, dynamic> j) {
    final id = _optStr(j['recipe']);
    final t = _str(j['title']).trim();
    if ((id == null || id.isEmpty) && t.isEmpty) return null;
    String cut(String v, int n) => v.length > n ? v.substring(0, n) : v;
    final n = _int(j['servings']);
    return EventDish(
      recipeId: id == null || id.isEmpty ? null : id,
      title: cut(t, 120),
      cook: cut(_str(j['cook']).trim(), 40),
      category: j['category'] is String ? categoryFrom(j['category'] as String) : null,
      servings: n < 0 ? 0 : (n > 999 ? 999 : n),
      ingredients: _maps(j['ingredients']).take(200).map(Ingredient.fromJson).toList(),
    );
  }
}

/// Menù di un evento (una cena, una festa): data, luogo, commensali e piatti, ognuno con chi lo prepara.
/// È separato dalle ricette e dalla pianificazione della settimana; resta sul telefono (entra nei backup).
class MenuEvent {
  String id;
  String title;

  /// Giorno ("2026-12-24"), '' se non ancora deciso.
  String date;
  String location;
  int guests;

  /// Commensali per nome (facoltativi): se ci sono, il numero `guests` è quanti sono.
  List<EventGuest> people;
  List<EventDish> dishes;
  String notes;
  int updatedAt;

  /// Gruppo con cui è condiviso (null = solo su questo telefono).
  String? bookId;

  /// Chi l'ha creato (nome mostrato nei gruppi).
  String createdByName;

  MenuEvent({
    String? id,
    this.title = '',
    this.date = '',
    this.location = '',
    this.guests = 4,
    List<EventGuest>? people,
    List<EventDish>? dishes,
    this.notes = '',
    int? updatedAt,
    this.bookId,
    this.createdByName = '',
  })  : id = id ?? newId(),
        people = people ?? [],
        dishes = dishes ?? [],
        updatedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;

  String get displayTitle => title.trim().isEmpty ? tr('event.untitled') : title.trim();

  DateTime? get day => DateTime.tryParse(date);

  /// Commensali che hanno confermato.
  int get confirmedCount => people.where((p) => p.confirmed).length;

  /// Persone che preparano qualcosa, in ordine alfabetico.
  List<String> get cooks {
    final s = {for (final d in dishes) if (d.cook.isNotEmpty) d.cook};
    return s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  /// Ricette dei piatti per la lista della spesa: quelle dell'app o le copie salvate nei piatti.
  Recipe? Function(String id) dishLookup(Recipe? Function(String id) byId) {
    final copies = {for (final d in dishes) if (d.recipeId != null) d.recipeId!: d};
    return (id) => copies[id]?.recipeWith(byId) ?? byId(id);
  }

  /// Piatti presi dall'app come voci per la lista della spesa (porzioni = commensali, con chi li prepara).
  List<PlanEntry> get shoppingEntries => [
        for (final d in dishes)
          if (d.recipeId != null) PlanEntry(recipeId: d.recipeId!, servings: guests, cooks: {if (d.cook.isNotEmpty) d.recipeId!: d.cook}),
      ];

  Map<String, dynamic> toJson({bool withIngredients = true}) => {
        'id': id,
        'title': title,
        'date': date,
        'location': location,
        'guests': guests,
        if (people.isNotEmpty) 'people': [for (final p in people) p.toJson()],
        'dishes': [for (final d in dishes) d.toJson(withIngredients: withIngredients)],
        'notes': notes,
        'updatedAt': updatedAt,
        if (bookId != null) 'bookId': bookId,
        if (createdByName.isNotEmpty) 'createdByName': createdByName,
      };

  static MenuEvent? fromJson(Map<String, dynamic> j) {
    final id = _optStr(j['id']);
    if (id == null || id.isEmpty) return null;
    final g = _int(j['guests']);
    return MenuEvent(
      id: id,
      title: _str(j['title']),
      date: _str(j['date']),
      location: _str(j['location']),
      guests: g < 1 ? 1 : (g > 999 ? 999 : g),
      people: [
        for (final p in (j['people'] is List ? j['people'] as List : const []))
          if (EventGuest.fromJson(p) case final g?) g,
      ].take(999).toList(),
      dishes: _maps(j['dishes']).map(EventDish.fromJson).whereType<EventDish>().toList(),
      notes: _str(j['notes']),
      updatedAt: _int(j['updatedAt']),
      bookId: _optStr(j['bookId']),
      createdByName: _str(j['createdByName']),
    );
  }
}

class UserData {
  List<Recipe> recipes;

  String? personalBookId;
  List<FamilyGroup> groups;

  /// Foto già caricate online, come "bookId/photoId".
  Set<String> uploaded;

  /// Pianificazione dei pasti (solo su questo telefono).
  MealPlan plan;

  /// Premi della pubblicità (versione gratuita): livello raggiunto (0–2), video verso il prossimo livello,
  /// categoria sbloccata con il primo livello (null = non ancora scelta).
  int rewardLevel;
  int rewardProgress;
  RecipeCategory? rewardCategory;

  UserData({
    List<Recipe>? recipes,
    this.personalBookId,
    List<FamilyGroup>? groups,
    Set<String>? uploaded,
    MealPlan? plan,
    this.rewardLevel = 0,
    this.rewardProgress = 0,
    this.rewardCategory,
  })  : recipes = recipes ?? [],
        groups = groups ?? [],
        uploaded = uploaded ?? {},
        plan = plan ?? MealPlan();

  FamilyGroup? groupById(String? id) => groups.where((g) => g.id == id).firstOrNull;

  Map<String, dynamic> toJson() => {
        'recipes': recipes.map((r) => r.toJson()).toList(),
        'personalBookId': personalBookId,
        'groups': groups.map((g) => g.toJson()).toList(),
        'uploaded': uploaded.toList(),
        'plan': plan.toJson(),
        if (rewardLevel > 0) 'rewardLevel': rewardLevel,
        if (rewardProgress > 0) 'rewardProgress': rewardProgress,
        if (rewardCategory != null) 'rewardCategory': rewardCategory!.name,
      };

  factory UserData.fromJson(Map<String, dynamic> j) => UserData(
        recipes: _maps(j['recipes']).map(Recipe.fromJson).toList(),
        personalBookId: _optStr(j['personalBookId']),
        groups: [
          for (final g in _maps(j['groups']))
            if (g['id'] is String) FamilyGroup.fromJson(g),
        ],
        uploaded: _strings(j['uploaded']).toSet(),
        plan: MealPlan.fromJson(j['plan']),
        rewardLevel: _int(j['rewardLevel']).clamp(0, 2),
        rewardProgress: _int(j['rewardProgress']).clamp(0, 99),
        rewardCategory: RecipeCategory.values.asNameMap()[j['rewardCategory']],
      );
}

enum AccountMode { local, cloud }

class Session {
  final AccountMode mode;

  final String key;
  final String displayName;
  final String? email;

  Session({
    required this.mode,
    required this.key,
    required this.displayName,
    this.email,
  });

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'key': key,
        'displayName': displayName,
        'email': email,
      };

  static Session? fromJson(Map<String, dynamic>? j) {
    final key = j?['key'];
    if (j == null || key is! String || key.isEmpty) return null;
    final name = j['displayName'];
    final email = j['email'];
    return Session(
      mode: j['mode'] == 'cloud' ? AccountMode.cloud : AccountMode.local,
      key: key,
      displayName: name is String ? name : '',
      email: email is String ? email : null,
    );
  }

  /// Nome dei file di questo account. Per i nomi con caratteri non semplici (punti, spazi, accenti,
  /// altri alfabeti) si aggiunge un'impronta del nome, così «mario.rossi» e «mario_rossi» (o due nomi
  /// cinesi) non finiscono nello stesso file.
  String get storageKey {
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    if (safe == key) return '${mode.name}_$key';
    return '${mode.name}_${safe}_${_fingerprint(key)}';
  }

  /// Come [storageKey] prima della 1.10.1 (solo per recuperare i file già salvati).
  String get legacyStorageKey => '${mode.name}_${key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}';

  /// Impronta breve e stabile (FNV-1a a 32 bit sui caratteri UTF-16), in esadecimale.
  static String _fingerprint(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }
}
