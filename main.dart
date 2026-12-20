// FixMester - main.dart (javított változat)
//
// Felépítés:
//   1. Konstansok
//   2. Modellek
//   3. Adatréteg (ExpertRepository)  <-- ide csatlakozik majd a szerver
//   4. Segédek (képek, hívás, dialógusok)
//   5. Képernyők és ablakok
//
// SZERVER CSATLAKOZTATÁSA KÉSŐBB:
//   Írj egy osztályt, ami megvalósítja az ExpertRepository-t (REST, Firebase
//   stb.), és a main() függvényben a LocalExpertRepository helyett azt add át.
//   A képernyők nem változnak. Szerveren legyen megoldva: bejelentkezés,
//   admin jogosultság, a törlési kód ellenőrzése, értékelés-védelem, képfeltöltés.
//
// Szükséges csomagok (pubspec.yaml): url_launcher, image_picker

import 'dart:async';
import 'dart:io' show File;
import 'dart:math' show Random;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  runApp(FixMesterApp(repository: LocalExpertRepository()));
}

// ---------------------------------------------------------------------------
// 1. KONSTANSOK
// ---------------------------------------------------------------------------

const String kAllProfessions = 'Összes szakma';
const String kAllDistricts = 'Minden kerület';

const List<String> kProfessions = [
  'Vízszerelő',
  'Villanyszerelő',
  'Klímaszerelő',
  'Fűtésszerelő',
  'Festő',
  'Burkoló',
  'Asztalos',
  'Duguláselhárító',
  'Redőnyös',
  'Zár-, és biztonságtechnika',
  'Kertész / Fakivágás',
  'Kárpitos',
  'Kőműves',
  'Takarító',
];

const List<String> kDistricts = [
  'I. kerület',
  'II. kerület',
  'III. kerület',
  'IV. kerület',
  'XI. kerület',
  'XII. kerület',
  'XIII. kerület',
  'XIV. kerület',
  'XVI. kerület',
];

const int kMaxWorkPhotos = 8;

/// Csak fejlesztéshez: true-ra állítva DEBUG módban megjelenik az admin felület.
/// Éles (release) buildben sosem aktív. Valódi adminhoz szerveres bejelentkezés kell.
const bool kDevAdmin = false;

// ---------------------------------------------------------------------------
// 2. MODELLEK
// ---------------------------------------------------------------------------

class Review {
  final String authorName;
  final String comment;
  final int rating; // 1-5
  final String date;

  const Review({
    required this.authorName,
    required this.comment,
    required this.rating,
    required this.date,
  });
}

class Expert {
  final String id;
  final String name;
  final String prof;
  final List<String> dists;
  final String phone;
  final String email;
  final String bio;
  final String avatar; // hálózati URL vagy helyi fájl útvonal
  final String badge;
  final List<String> workPhotos;
  final List<Review> reviews;
  int profileViews;
  int callClicks;

  Expert({
    required this.id,
    required this.name,
    required this.prof,
    required this.dists,
    required this.phone,
    required this.email,
    required this.bio,
    required this.avatar,
    required this.badge,
    required this.workPhotos,
    required this.reviews,
    this.profileViews = 0,
    this.callClicks = 0,
  });

  /// Az értékelések átlaga, vagy null, ha még nincs értékelés.
  double? get rating {
    if (reviews.isEmpty) return null;
    final sum = reviews.fold<int>(0, (s, r) => s + r.rating);
    return sum / reviews.length;
  }

  String get ratingText => rating == null ? 'Új' : rating!.toStringAsFixed(1);
}

/// Az űrlapról összegyűjtött adatok egy új regisztrációhoz.
class NewExpertData {
  final String name;
  final String prof;
  final List<String> dists;
  final String phone;
  final String email;
  final String bio;
  final String avatarPath;
  final List<String> workPhotoPaths;

  const NewExpertData({
    required this.name,
    required this.prof,
    required this.dists,
    required this.phone,
    required this.email,
    required this.bio,
    required this.avatarPath,
    required this.workPhotoPaths,
  });
}

class RegistrationResult {
  final Expert expert;
  final String deleteCode;
  const RegistrationResult(this.expert, this.deleteCode);
}

/// Felhasználónak is megmutatható hiba az adatrétegből.
class RepositoryException implements Exception {
  final String message;
  const RepositoryException(this.message);

  @override
  String toString() => message;
}

String errorText(Object error) => error is RepositoryException
    ? error.message
    : 'Valami hiba történt, próbáld újra!';

// ---------------------------------------------------------------------------
// 3. ADATRÉTEG
// ---------------------------------------------------------------------------

abstract class ExpertRepository {
  /// Admin jogosultság. Szerverrel: a bejelentkezett felhasználó szerepköre.
  bool get isAdmin;

  Future<List<Expert>> fetchExperts();
  Future<RegistrationResult> register(NewExpertData data);
  Future<void> deleteExpert(String id, {String? deleteCode});
  Future<Expert> addReview(String expertId, Review review);
  Future<void> trackProfileView(String expertId);
  Future<void> trackCall(String expertId);
}

/// Memóriában tárolt megoldás. Az app újraindításakor minden elvész,
/// ezt váltja majd ki a szerver.
class LocalExpertRepository implements ExpertRepository {
  int _counter = 0;

  // DEMÓ adatok: éles verzióból ezeket el kell távolítani.
  final List<Expert> _experts = [
    Expert(
      id: 'demo-1',
      name: 'Kovács Péter',
      prof: 'Vízszerelő',
      dists: ['XI. kerület', 'XII. kerület', 'I. kerület'],
      phone: '+36305551234',
      email: 'kovacs.peter@fixmester.hu',
      badge: 'Ellenőrzött szakember',
      bio:
          '20 év tapasztalat csőtörés elhárításban és fürdőszoba felújításban.',
      avatar: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150&auto=format&fit=crop&q=80',
      workPhotos: [
        'https://images.unsplash.com/photo-1581092160607-ee22621dd758?w=500&auto=format&fit=crop&q=60',
        'https://images.unsplash.com/photo-1542013936693-8846383c0abd?w=500&auto=format&fit=crop&q=60',
      ],
      reviews: [
        const Review(
          authorName: 'Nagy Anna',
          comment: 'Nagyon pontos és precíz munkát végzett!',
          rating: 5,
          date: '2026.05.12',
        ),
      ],
      profileViews: 120,
      callClicks: 28,
    ),
    Expert(
      id: 'demo-2',
      name: 'Molnár Ferenc',
      prof: 'Kertész / Fakivágás',
      dists: ['II. kerület', 'XII. kerület', 'XI. kerület'],
      phone: '+36708884321',
      email: 'molnar.ferenc@fixmester.hu',
      badge: 'Ellenőrzött szakember',
      bio: 'Veszélyes fakivágás alpinista technikával, gallyazás és kertfenntartás.',
      avatar: 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?w=150&auto=format&fit=crop&q=80',
      workPhotos: [
        'https://images.unsplash.com/photo-1589939705384-5185137a7f0f?w=500&auto=format&fit=crop&q=60',
      ],
      reviews: [
        const Review(
          authorName: 'Kovács Judit',
          comment: 'Gyorsan és biztonságosan kivágták a nagy diófát.',
          rating: 5,
          date: '2026.06.02',
        ),
      ],
      profileViews: 95,
      callClicks: 22,
    ),
  ];

  // Szakember azonosító -> titkos törlési kód (demo kódok a seed adatokhoz).
  final Map<String, String> _deleteCodes = {
    'demo-1': 'FM-REF-001',
    'demo-2': 'FM-REF-002',
  };

  Future<void> _latency() =>
      Future<void>.delayed(const Duration(milliseconds: 250));

  String _newCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final part = List.generate(
      8,
      (_) => chars[rnd.nextInt(chars.length)],
    ).join();
    return 'FM-$part';
  }

  Expert _find(String id) {
    final index = _experts.indexWhere((e) => e.id == id);
    if (index == -1) {
      throw const RepositoryException('A szakember már nem található.');
    }
    return _experts[index];
  }

  @override
  bool get isAdmin => kDevAdmin && kDebugMode;

  @override
  Future<List<Expert>> fetchExperts() async {
    await _latency();
    return List<Expert>.of(_experts);
  }

  @override
  Future<RegistrationResult> register(NewExpertData d) async {
    await _latency();
    final expert = Expert(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}-${_counter++}',
      name: d.name,
      prof: d.prof,
      dists: List<String>.of(d.dists),
      phone: d.phone,
      email: d.email,
      badge: 'Új regisztrált',
      bio: d.bio.isNotEmpty ? d.bio : 'Szakember leírása.',
      avatar: d.avatarPath,
      workPhotos: List<String>.of(d.workPhotoPaths),
      reviews: [],
      profileViews: 1,
    );
    final code = _newCode();
    _experts.insert(0, expert);
    _deleteCodes[expert.id] = code;
    return RegistrationResult(expert, code);
  }

  @override
  Future<void> deleteExpert(String id, {String? deleteCode}) async {
    await _latency();
    final expert = _find(id);
    final ok =
        deleteCode != null &&
        deleteCode.trim().toUpperCase() == _deleteCodes[id];
    if (!isAdmin && !ok) {
      throw const RepositoryException(
        'Hibás kód! Csak a saját profilodat törölheted.',
      );
    }
    _experts.remove(expert);
    _deleteCodes.remove(id);
  }

  @override
  Future<Expert> addReview(String expertId, Review review) async {
    await _latency();
    if (review.authorName.trim().isEmpty || review.comment.trim().isEmpty) {
      throw const RepositoryException('Írd be a neved és a véleményed!');
    }
    if (review.rating < 1 || review.rating > 5) {
      throw const RepositoryException(
        'Az értékelés 1 és 5 csillag között lehet.',
      );
    }
    final expert = _find(expertId);
    expert.reviews.insert(0, review);
    return expert;
  }

  @override
  Future<void> trackProfileView(String expertId) async {
    _find(expertId).profileViews++;
  }

  @override
  Future<void> trackCall(String expertId) async {
    _find(expertId).callClicks++;
  }
}

// ---------------------------------------------------------------------------
// 4. SEGÉDEK
// ---------------------------------------------------------------------------

String formatToday() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}.${two(n.month)}.${two(n.day)}';
}

/// Hálózati URL-t és helyi (galériából választott) fájlt is kezel.
/// Weben a kiválasztott kép blob-link, ezért ott mindig NetworkImage kell.
ImageProvider imageProviderFor(String path) {
  if (kIsWeb || path.startsWith('http')) {
    return NetworkImage(path);
  }
  return FileImage(File(path));
}

class AppImage extends StatelessWidget {
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  const AppImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) {
    return Image(
      image: imageProviderFor(path),
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stack) => Container(
        width: width,
        height: height,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
      ),
    );
  }
}

class ExpertAvatar extends StatelessWidget {
  final String path;
  final double radius;

  const ExpertAvatar({super.key, required this.path, required this.radius});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: Colors.orange.shade100,
      child: ClipOval(
        child: AppImage(path: path, width: radius * 2, height: radius * 2),
      ),
    );
  }
}

class StarRow extends StatelessWidget {
  final int rating;
  final double size;

  const StarRow({super.key, required this.rating, this.size = 14});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < rating ? Icons.star : Icons.star_border,
          color: Colors.amber,
          size: size,
        ),
      ),
    );
  }
}

void showMessage(
  BuildContext context,
  String text, {
  Color color = Colors.black87,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Törlés',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Tárcsázó megnyitása. Ha nem sikerül, kiírja a számot, hogy kézzel is hívható legyen.
Future<void> callExpert(
  BuildContext context,
  ExpertRepository repo,
  Expert expert,
) async {
  unawaited(repo.trackCall(expert.id).catchError((_) {}));

  final number = expert.phone.replaceAll(RegExp(r'[^\d+]'), '');
  var launched = false;
  try {
    launched = await launchUrl(Uri(scheme: 'tel', path: number));
  } catch (_) {
    launched = false;
  }

  if (!launched && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nem sikerült tárcsázni'),
        content: SelectableText('Hívd a számot kézzel: ${expert.phone}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Rendben'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. KÉPERNYŐK
// ---------------------------------------------------------------------------

class FixMesterApp extends StatelessWidget {
  final ExpertRepository repository;

  const FixMesterApp({super.key, required this.repository});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FixMester',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.orange,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        fontFamily: 'Roboto',
      ),
      home: SplashScreen(repository: repository),
    );
  }
}

// --- Splash ----------------------------------------------------------------

class SplashScreen extends StatefulWidget {
  final ExpertRepository repository;

  const SplashScreen({super.key, required this.repository});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => FixMesterHomePage(repository: widget.repository),
        ),
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.orange,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(25),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: const Text(
                'FM',
                style: TextStyle(
                  color: Colors.orange,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'FixMester',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Megbízható szakemberek a te kerületedben',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 40),
            const CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Főoldal ---------------------------------------------------------------

class FixMesterHomePage extends StatefulWidget {
  final ExpertRepository repository;

  const FixMesterHomePage({super.key, required this.repository});

  @override
  State<FixMesterHomePage> createState() => _FixMesterHomePageState();
}

class _FixMesterHomePageState extends State<FixMesterHomePage> {
  ExpertRepository get repo => widget.repository;

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _selectedProf = kAllProfessions;
  String _selectedDist = kAllDistricts;

  List<Expert> _experts = [];
  bool _loading = true;
  String? _error;

  static const _sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await repo.fetchExperts();
      if (!mounted) return;
      setState(() {
        _experts = list;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) {
          _error = 'A szakemberek betöltése nem sikerült. Próbáld újra!';
        }
      });
    }
  }

  List<Expert> get _filtered {
    final q = _query.trim().toLowerCase();
    return _experts.where((e) {
      final matchSearch =
          q.isEmpty ||
          e.name.toLowerCase().contains(q) ||
          e.prof.toLowerCase().contains(q);
      final matchProf =
          _selectedProf == kAllProfessions || e.prof == _selectedProf;
      final matchDist =
          _selectedDist == kAllDistricts || e.dists.contains(_selectedDist);
      return matchSearch && matchProf && matchDist;
    }).toList();
  }

  Future<void> _openRegistration() async {
    final result = await showModalBottomSheet<RegistrationResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => RegistrationSheet(onSubmit: repo.register),
    );
    if (result == null || !mounted) return;
    await _load(silent: true);
    if (!mounted) return;
    await _showDeleteCode(result.deleteCode);
  }

  Future<void> _showDeleteCode(String code) {
    var copied = false;
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Sikeres regisztráció!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('A profilod elmentve.\n\nA SAJÁT TÖRLÉSI KÓDOD:'),
              const SizedBox(height: 10),
              SelectableText(
                code,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Őrizd meg, mert később csak ezzel tudod törölni a profilodat. '
                'Ezt a kódot később nem tudjuk újra megmutatni.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                setDialogState(() => copied = true);
              },
              child: Text(copied ? 'Kimásolva' : 'Másolás'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Rendben'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetail(Expert expert) async {
    unawaited(repo.trackProfileView(expert.id).catchError((_) {}));
    final deleted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => ExpertDetailSheet(expert: expert, repository: repo),
    );
    if (!mounted) return;
    await _load(silent: true);
    if (deleted == true && mounted) {
      showMessage(context, 'Szakember sikeresen törölve!', color: Colors.red);
    }
  }

  Future<void> _openAdminSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: _sheetShape,
      builder: (_) => AdminRegistrationsSheet(repository: repo),
    );
    if (mounted) await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final isAdmin = repo.isAdmin;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isAdmin ? Colors.red.shade800 : Colors.orange,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                isAdmin ? 'ADMIN' : 'FM',
                style: TextStyle(
                  color: isAdmin ? Colors.red.shade800 : Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              isAdmin ? 'FixMester [ADMIN]' : 'FixMester',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                'Béta',
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.list_alt, color: Colors.white),
              tooltip: 'Regisztráltak megtekintése',
              onPressed: _openAdminSheet,
            ),
          IconButton(
            icon: const Icon(Icons.person_add, color: Colors.white),
            tooltip: 'Új Szaki',
            onPressed: _openRegistration,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilters(),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isAdmin
                      ? 'Szakemberek kezelése (Admin)'
                      : 'Elérhető Szakemberek',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isAdmin ? Colors.red.shade800 : Colors.black,
                  ),
                ),
                Text(
                  '${filtered.length} szaki',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
          ),
          Expanded(child: _buildList(filtered)),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.white,
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: (val) => setState(() => _query = val),
            decoration: InputDecoration(
              hintText: 'Keresés név vagy szakma szerint...',
              prefixIcon: const Icon(Icons.search, color: Colors.grey),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  value: _selectedProf,
                  isExpanded: true,
                  items: [kAllProfessions, ...kProfessions]
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text(p, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setState(() => _selectedProf = val ?? kAllProfessions),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButton<String>(
                  value: _selectedDist,
                  isExpanded: true,
                  items: [kAllDistricts, ...kDistricts]
                      .map(
                        (d) => DropdownMenuItem(
                          value: d,
                          child: Text(d, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                  onChanged: (val) =>
                      setState(() => _selectedDist = val ?? kAllDistricts),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<Expert> filtered) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _load(),
                child: const Text('Újrapróbálás'),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: filtered.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Nincs a keresésnek megfelelő szakember.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final item = filtered[index];
                return ExpertCard(
                  expert: item,
                  onCall: () => callExpert(context, repo, item),
                  onOpen: () => _openDetail(item),
                );
              },
            ),
    );
  }
}

// --- Szakember kártya ------------------------------------------------------

class ExpertCard extends StatelessWidget {
  final Expert expert;
  final VoidCallback onCall;
  final VoidCallback onOpen;

  const ExpertCard({
    super.key,
    required this.expert,
    required this.onCall,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final count = expert.reviews.length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExpertAvatar(path: expert.avatar, radius: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          expert.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        expert.dists.isNotEmpty ? expert.dists.first : '',
                        style: const TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    expert.prof,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.location_pin,
                        size: 14,
                        color: Colors.red,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${expert.dists.length} kerületben vállal munkát',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.star, size: 14, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(
                        '${expert.ratingText} ($count)',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: onCall,
                        icon: const Icon(
                          Icons.phone,
                          size: 14,
                          color: Colors.green,
                        ),
                        label: const Text(
                          'Hívás',
                          style: TextStyle(color: Colors.green, fontSize: 12),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: onOpen,
                        icon: const Icon(
                          Icons.visibility,
                          size: 14,
                          color: Colors.white,
                        ),
                        label: const Text(
                          'Profil megtekintése',
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Részletes adatlap -----------------------------------------------------

class ExpertDetailSheet extends StatefulWidget {
  final Expert expert;
  final ExpertRepository repository;

  const ExpertDetailSheet({
    super.key,
    required this.expert,
    required this.repository,
  });

  @override
  State<ExpertDetailSheet> createState() => _ExpertDetailSheetState();
}

class _ExpertDetailSheetState extends State<ExpertDetailSheet> {
  late Expert _expert = widget.expert;

  Future<void> _addReview() async {
    final updated = await showDialog<Expert>(
      context: context,
      builder: (_) => AddReviewDialog(
        expertName: _expert.name,
        onSubmit: (review) => widget.repository.addReview(_expert.id, review),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _expert = updated);
    }
  }

  Future<void> _delete() async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteExpertDialog(
        expertName: _expert.name,
        isAdmin: widget.repository.isAdmin,
        onSubmit: (code) =>
            widget.repository.deleteExpert(_expert.id, deleteCode: code),
      ),
    );
    if (deleted == true && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _expert;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ExpertAvatar(path: e.avatar, radius: 35),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          e.prof,
                          style: const TextStyle(
                            color: Colors.orange,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Kerületek: ${e.dists.join(", ")}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    e.ratingText,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    ' (${e.reviews.length} értékelés)',
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _phoneCard(e),
              const SizedBox(height: 20),
              const Text(
                'Bemutatkozás',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                e.bio,
                style: const TextStyle(color: Colors.black87, fontSize: 14),
              ),
              const SizedBox(height: 20),
              const Text(
                'Munkák képei',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 10),
              _workPhotos(e),
              const SizedBox(height: 24),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _delete,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.red,
                    size: 16,
                  ),
                  label: const Text(
                    'Saját feltöltés törlése',
                    style: TextStyle(color: Colors.red),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Ügyfelek értékelései',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  OutlinedButton.icon(
                    onPressed: _addReview,
                    icon: const Icon(
                      Icons.rate_review,
                      size: 14,
                      color: Colors.orange,
                    ),
                    label: const Text(
                      'Értékelés',
                      style: TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: Colors.orange.shade300),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (e.reviews.isEmpty)
                const Text(
                  'Még nincs értékelés.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                )
              else
                ...e.reviews.map(_reviewCard),
              const SizedBox(height: 30),
            ],
          ),
        );
      },
    );
  }

  Widget _phoneCard(Expert e) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Telefonszám',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  e.phone,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => callExpert(context, widget.repository, e),
                icon: const Icon(Icons.phone, size: 14),
                label: const Text('Hívás', style: TextStyle(fontSize: 12)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _workPhotos(Expert e) {
    if (e.workPhotos.isEmpty) {
      return const Text(
        'Nincsenek feltöltött munkaképek.',
        style: TextStyle(color: Colors.grey, fontSize: 13),
      );
    }
    return SizedBox(
      height: 120,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: e.workPhotos.length,
        itemBuilder: (context, index) {
          return Container(
            margin: const EdgeInsets.only(right: 10),
            width: 160,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AppImage(
                path: e.workPhotos[index],
                width: 160,
                height: 120,
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _reviewCard(Review rev) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: Colors.grey.shade100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    rev.authorName,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  rev.date,
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                StarRow(rating: rev.rating),
                const SizedBox(width: 6),
                Text(
                  '${rev.rating}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              rev.comment,
              style: const TextStyle(fontSize: 13, color: Colors.black87),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Értékelés írása -------------------------------------------------------

class AddReviewDialog extends StatefulWidget {
  final String expertName;
  final Future<Expert> Function(Review review) onSubmit;

  const AddReviewDialog({
    super.key,
    required this.expertName,
    required this.onSubmit,
  });

  @override
  State<AddReviewDialog> createState() => _AddReviewDialogState();
}

class _AddReviewDialogState extends State<AddReviewDialog> {
  final TextEditingController _nameC = TextEditingController();
  final TextEditingController _commentC = TextEditingController();
  int _rating = 5;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameC.dispose();
    _commentC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameC.text.trim();
    final comment = _commentC.text.trim();
    if (name.isEmpty || comment.isEmpty) {
      setState(() => _error = 'Írd be a neved és a véleményed!');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.onSubmit(
        Review(
          authorName: name,
          comment: comment,
          rating: _rating,
          date: formatToday(),
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Értékelés: ${widget.expertName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameC,
              enabled: !_busy,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Neved'),
            ),
            const Text(
              'Csillagok:',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            Row(
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36),
                    icon: Icon(
                      i <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                    ),
                    onPressed: _busy ? null : () => setState(() => _rating = i),
                  ),
                Text(
                  '$_rating',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                  ),
                ),
              ],
            ),
            TextField(
              controller: _commentC,
              enabled: !_busy,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Vélemény...'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Küldés'),
        ),
      ],
    );
  }
}

// --- Profil törlése --------------------------------------------------------

class DeleteExpertDialog extends StatefulWidget {
  final String expertName;
  final bool isAdmin;
  final Future<void> Function(String code) onSubmit;

  const DeleteExpertDialog({
    super.key,
    required this.expertName,
    required this.isAdmin,
    required this.onSubmit,
  });

  @override
  State<DeleteExpertDialog> createState() => _DeleteExpertDialogState();
}

class _DeleteExpertDialogState extends State<DeleteExpertDialog> {
  final TextEditingController _codeC = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(_codeC.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Profil törlése: ${widget.expertName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.isAdmin
                ? 'Admin módban kód nélkül is törölheted a profilt.'
                : 'Add meg a regisztrációkor kapott törlési kódot:',
          ),
          const SizedBox(height: 10),
          if (!widget.isAdmin)
            TextField(
              controller: _codeC,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Törlési kód (pl. FM-XXXXXXXX)',
                errorText: _error,
              ),
            )
          else if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Törlés'),
        ),
      ],
    );
  }
}

// --- Regisztráció ----------------------------------------------------------

class RegistrationSheet extends StatefulWidget {
  final Future<RegistrationResult> Function(NewExpertData data) onSubmit;

  const RegistrationSheet({super.key, required this.onSubmit});

  @override
  State<RegistrationSheet> createState() => _RegistrationSheetState();
}

class _RegistrationSheetState extends State<RegistrationSheet> {
  final TextEditingController _nameC = TextEditingController();
  final TextEditingController _phoneC = TextEditingController();
  final TextEditingController _emailC = TextEditingController();
  final TextEditingController _bioC = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _prof = kProfessions.first;
  final Set<String> _selectedDists = {};
  String? _avatarPath;
  final List<String> _workPhotos = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameC.dispose();
    _phoneC.dispose();
    _emailC.dispose();
    _bioC.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool avatar}) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;
      setState(() {
        if (avatar) {
          _avatarPath = image.path;
        } else {
          _workPhotos.add(image.path);
        }
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'Nem sikerült megnyitni a galériát. Ellenőrizd az engedélyeket!',
      );
    }
  }

  String? _validate() {
    if (_avatarPath == null) return 'A profilkép feltöltése kötelező!';
    if (_nameC.text.trim().length < 3) return 'Add meg a teljes neved!';

    final phone = _phoneC.text.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^\+?[\d\s/()-]+$').hasMatch(phone) ||
        digits.length < 9 ||
        digits.length > 15) {
      return 'Érvénytelen telefonszám!';
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_emailC.text.trim())) {
      return 'Érvénytelen e-mail cím!';
    }
    if (_selectedDists.isEmpty) {
      return 'Válassz ki legalább egy kerületet!';
    }
    return null;
  }

  Future<void> _submit() async {
    final problem = _validate();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(
        NewExpertData(
          name: _nameC.text.trim(),
          prof: _prof,
          dists: kDistricts.where(_selectedDists.contains).toList(),
          phone: _phoneC.text.trim(),
          email: _emailC.text.trim(),
          bio: _bioC.text.trim(),
          avatarPath: _avatarPath!,
          workPhotoPaths: List<String>.of(_workPhotos),
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Új szakember regisztrációja',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _avatarPicker(),
            const SizedBox(height: 12),
            _workPhotoPicker(),
            const SizedBox(height: 8),
            TextField(
              controller: _nameC,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Név'),
            ),
            DropdownButtonFormField<String>(
              value: _prof,
              items: kProfessions
                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (val) => setState(() => _prof = val ?? _prof),
              decoration: const InputDecoration(
                labelText: 'Szakma / Szolgáltatás',
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Mely kerületekben vállalsz munkát?',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 130,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView(
                children: kDistricts.map((dist) {
                  return CheckboxListTile(
                    title: Text(dist, style: const TextStyle(fontSize: 13)),
                    value: _selectedDists.contains(dist),
                    activeColor: Colors.orange,
                    dense: true,
                    onChanged: _busy
                        ? null
                        : (checked) => setState(() {
                            if (checked == true) {
                              _selectedDists.add(dist);
                            } else {
                              _selectedDists.remove(dist);
                            }
                          }),
                  );
                }).toList(),
              ),
            ),
            TextField(
              controller: _phoneC,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telefonszám'),
            ),
            TextField(
              controller: _emailC,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Valódi E-mail cím'),
            ),
            TextField(
              controller: _bioC,
              enabled: !_busy,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Rövid leírás'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Regisztráció elküldése'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarPicker() {
    return Center(
      child: Column(
        children: [
          _avatarPath == null
              ? CircleAvatar(
                  radius: 45,
                  backgroundColor: Colors.orange.shade100,
                  child: const Icon(
                    Icons.person,
                    size: 45,
                    color: Colors.orange,
                  ),
                )
              : ExpertAvatar(path: _avatarPath!, radius: 45),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _busy ? null : () => _pickImage(avatar: true),
            icon: const Icon(Icons.photo_library, size: 16),
            label: const Text('Profilkép kiválasztása (Galéria)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _workPhotoPicker() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Munkák képei a galériából:',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: Colors.orange,
            ),
          ),
          const SizedBox(height: 8),
          if (_workPhotos.isEmpty)
            const Text(
              'Még nincs munkakép hozzáadva.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            )
          else
            SizedBox(
              height: 64,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _workPhotos.length,
                itemBuilder: (context, index) {
                  return Stack(
                    children: [
                      Container(
                        margin: const EdgeInsets.only(right: 8, top: 4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AppImage(
                            path: _workPhotos[index],
                            width: 60,
                            height: 60,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: GestureDetector(
                          onTap: _busy
                              ? null
                              : () =>
                                    setState(() => _workPhotos.removeAt(index)),
                          child: const CircleAvatar(
                            radius: 9,
                            backgroundColor: Colors.red,
                            child: Icon(
                              Icons.close,
                              size: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: (_busy || _workPhotos.length >= kMaxWorkPhotos)
                ? null
                : () => _pickImage(avatar: false),
            icon: const Icon(
              Icons.add_photo_alternate,
              size: 16,
              color: Colors.orange,
            ),
            label: Text(
              'Munkakép hozzáadása (${_workPhotos.length}/$kMaxWorkPhotos)',
              style: const TextStyle(color: Colors.orange),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.orange),
            ),
          ),
        ],
      ),
    );
  }
}

// --- Admin lista (csak admin jogosultsággal érhető el) ----------------------

class AdminRegistrationsSheet extends StatefulWidget {
  final ExpertRepository repository;

  const AdminRegistrationsSheet({super.key, required this.repository});

  @override
  State<AdminRegistrationsSheet> createState() =>
      _AdminRegistrationsSheetState();
}

class _AdminRegistrationsSheetState extends State<AdminRegistrationsSheet> {
  List<Expert> _experts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repository.fetchExperts();
      if (!mounted) return;
      setState(() {
        _experts = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorText(e);
      });
    }
  }

  Future<void> _delete(Expert expert) async {
    final ok = await confirmDialog(
      context,
      title: 'Törlés',
      message:
          '${expert.name} profilja véglegesen törlődik. Biztos vagy benne?',
    );
    if (!ok || !mounted) return;
    try {
      await widget.repository.deleteExpert(expert.id);
      if (!mounted) return;
      setState(() => _error = null);
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Admin: Regisztrációk kezelése',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _experts.length,
                    itemBuilder: (context, index) {
                      final exp = _experts[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        elevation: 1,
                        child: ListTile(
                          leading: ExpertAvatar(path: exp.avatar, radius: 20),
                          title: Text(
                            exp.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${exp.prof} | Kerületek: ${exp.dists.join(", ")}\n'
                            'Tel: ${exp.phone}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => _delete(exp),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
