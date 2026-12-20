// FixMester - main.dart (javított változat)
//
// Felépítés:
//   1. Konstansok
//   2. Modellek
//   3. Adatréteg (ExpertRepository)  <-- ide csatlakozik majd a szerver
//   4. Segédek (képek, hívás, dialógusok)
//   5. Képernyők és ablakok
//
// ADATRÉTEG:
//   Az app a FirebaseExpertRepository-t használja (bejelentkezés, adatbázis,
//   képtár), ha a kAndroidFirebaseOptions / kIosFirebaseOptions ki van töltve az
//   adott telefontípusra. Különben a LocalExpertRepository fut (demó adatok a
//   memóriában). A Firebase biztonsági szabályai a firestore.rules és a
//   storage.rules fájlokban vannak, ezeket a Firebase konzolba kell másolni.
//
// Szükséges csomagok (pubspec.yaml): url_launcher, image_picker, firebase_core,
// firebase_auth, cloud_firestore, firebase_storage

import 'dart:async';
import 'dart:io' show File;
import 'dart:math' show Random;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueListenable,
        defaultTargetPlatform,
        kDebugMode,
        kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(FixMesterApp(repository: await createRepository()));
  } catch (e) {
    if (kDebugMode) debugPrint('Indítási hiba: $e');
    runApp(const StartupErrorApp());
  }
}

/// Firebase-t használ, ha az adott telefontípusra ki van töltve a beállítás,
/// különben a helyi demó adatokat.
Future<ExpertRepository> createRepository() async {
  final options = currentFirebaseOptions;
  if (options == null) return LocalExpertRepository();
  await Firebase.initializeApp(options: options);
  return FirebaseExpertRepository();
}

class StartupErrorApp extends StatelessWidget {
  const StartupErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Az app nem tudott elindulni. Ellenőrizd az '
              'internetkapcsolatot, és indítsd újra!',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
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
  'V. kerület',
  'VI. kerület',
  'VII. kerület',
  'VIII. kerület',
  'IX. kerület',
  'X. kerület',
  'XI. kerület',
  'XII. kerület',
  'XIII. kerület',
  'XIV. kerület',
  'XV. kerület',
  'XVI. kerület',
  'XVII. kerület',
  'XVIII. kerület',
  'XIX. kerület',
  'XX. kerület',
  'XXI. kerület',
  'XXII. kerület',
  'XXIII. kerület',
];

const int kMaxWorkPhotos = 8;

/// Ingyenes próbaidő (napokban) a regisztrációtól számítva, és a havi díj.
/// Amíg kEnforcePayment hamis, minden profil látható marad a próbaidő után is.
/// Igazra csak akkor állítsd, ha a fizetés már működik, és az ÁSZF "Díjak"
/// része is frissítve van.
const int kTrialDays = 30;
const int kMonthlyFeeHuf = 3000;
const bool kEnforcePayment = false;

/// Csak fejlesztéshez: true-ra állítva DEBUG módban megjelenik az admin felület.
/// Éles (release) buildben sosem aktív. Valódi adminhoz szerveres bejelentkezés kell.
const bool kDevAdmin = false;

/// SZOLGÁLTATÓI ADATOK AZ ÁSZF-HEZ ÉS AZ ADATVÉDELMI TÁJÉKOZTATÓHOZ.
/// Éles kiadás előtt írd át a szögletes zárójeles részeket a saját adataidra!
/// (Debug módban az app figyelmeztet, amíg valahol még szögletes zárójel van.)
const String kProviderName = '[SZOLGÁLTATÓ NEVE]';
const String kProviderSeat = '[SZÉKHELY / LEVELEZÉSI CÍM]';
const String kProviderRegNo = '[CÉGJEGYZÉKSZÁM / NYILVÁNTARTÁSI SZÁM]';
const String kProviderTaxNo = '[ADÓSZÁM]';
const String kContactEmail = '[KAPCSOLATI E-MAIL CÍM]';

/// Az ÁSZF és az adatvédelmi tájékoztató verziója (dátum). Ha módosítod a
/// szövegeket, írd át; szerverrel ezt kell elmenteni a regisztrációkor.
const String kLegalVersion = '2026-12-20';

bool get legalPlaceholdersLeft => [
  kProviderName,
  kProviderSeat,
  kProviderRegNo,
  kProviderTaxNo,
  kContactEmail,
  kProcessors,
].any((s) => s.startsWith('['));

/// FIREBASE BEÁLLÍTÁSOK
/// Az Android értékek a google-services.json fájlból valók. Ezek nem jelszavak,
/// minden kész appban benne vannak. A valódi védelmet a Firebase biztonsági
/// szabályai adják (firestore.rules, storage.rules).
const FirebaseOptions kAndroidFirebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyAw2NbL0whd8Oyw10EUeTWp_5txvH1WhVQ',
  appId: '1:13786235062:android:b4f9aff611da89dd4be617',
  messagingSenderId: '13786235062',
  projectId: 'fixmester-d5007',
  storageBucket: 'fixmester-d5007.firebasestorage.app',
);

/// iPhone: töltsd ki a GoogleService-Info.plist alapján (apiKey = API_KEY,
/// appId = GOOGLE_APP_ID, messagingSenderId = GCM_SENDER_ID, projectId =
/// PROJECT_ID, storageBucket = STORAGE_BUCKET, iosBundleId = BUNDLE_ID).
/// Amíg null, iPhone-on a demó adatok futnak.
const FirebaseOptions? kIosFirebaseOptions = null;

FirebaseOptions? get currentFirebaseOptions {
  if (kIsWeb) return null;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return kAndroidFirebaseOptions;
    case TargetPlatform.iOS:
      return kIosFirebaseOptions;
    default:
      return null;
  }
}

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

  /// Összesített értékelés. A Firebase-ben az adatlap tárolja, így a lista nem
  /// tölti be egyenként az összes értékelést.
  final int ratingSum;
  final int ratingCount;

  /// A regisztráció ideje, és az utolsó fizetett időszak vége. A fizetett
  /// időszakot csak a szerver állíthatja be (a biztonsági szabályok ezt
  /// tiltják az appnak).
  final DateTime? createdAt;
  final DateTime? paidUntil;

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
    this.ratingSum = 0,
    this.ratingCount = 0,
    this.createdAt,
    this.paidUntil,
  });

  /// A próbaidő vége, vagy null, ha nem ismerjük a regisztráció idejét.
  DateTime? get trialEnds => createdAt?.add(const Duration(days: kTrialDays));

  /// Eddig látható a profil: a próbaidő vagy a fizetett időszak vége, amelyik
  /// később van.
  DateTime? get visibleUntil {
    final trial = trialEnds;
    final paid = paidUntil;
    if (trial == null) return paid;
    if (paid != null && paid.isAfter(trial)) return paid;
    return trial;
  }

  bool isPaidAt(DateTime now) => paidUntil != null && paidUntil!.isAfter(now);

  /// Megjelenik-e a profil a listában. Amíg a fizetés nincs bekapcsolva,
  /// mindig igen.
  bool isVisibleAt(DateTime now) {
    if (!kEnforcePayment) return true;
    final until = visibleUntil;
    return until == null || now.isBefore(until);
  }

  /// Az értékelések száma.
  int get reviewCount => reviews.isNotEmpty ? reviews.length : ratingCount;

  /// Az értékelések átlaga, vagy null, ha még nincs értékelés.
  double? get rating {
    if (reviews.isNotEmpty) {
      final sum = reviews.fold<int>(0, (s, r) => s + r.rating);
      return sum / reviews.length;
    }
    if (ratingCount > 0) return ratingSum / ratingCount;
    return null;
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

  /// Az elfogadott ÁSZF / adatvédelmi tájékoztató verziója (kLegalVersion).
  /// Szerverrel a regisztráció időpontjával együtt kell eltárolni.
  final String acceptedLegalVersion;

  /// A belépéshez választott jelszó (csak Firebase-nél).
  final String? password;

  const NewExpertData({
    required this.name,
    required this.prof,
    required this.dists,
    required this.phone,
    required this.email,
    required this.bio,
    required this.avatarPath,
    required this.workPhotoPaths,
    required this.acceptedLegalVersion,
    this.password,
  });
}

class RegistrationResult {
  final Expert expert;

  /// Csak a helyi demó verzióban van törlési kód, Firebase-nél null
  /// (ott a belépett szakember a jelszavával töröl).
  final String? deleteCode;

  /// Igaz, ha a megerősítő e-mailt sikerült elküldeni (csak Firebase-nél).
  final bool verificationEmailSent;
  const RegistrationResult(
    this.expert,
    this.deleteCode, {
    this.verificationEmailSent = false,
  });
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

  /// Igaz, ha a szakemberek e-mail címmel és jelszóval lépnek be (Firebase).
  /// Hamis esetén a profil törléséhez a regisztrációkor kapott kód kell.
  bool get supportsLogin;

  /// A bejelentkezett szakember azonosítója, vagy null.
  ValueListenable<String?> get loggedInExpertId;

  /// Kezelheti-e (törölheti-e) a mostani felhasználó ezt a profilt.
  bool canManage(String expertId);

  Future<List<Expert>> fetchExperts();
  Future<List<Review>> fetchReviews(String expertId);
  Future<RegistrationResult> register(NewExpertData data);
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);
  Future<void> deleteExpert(String id, {String? deleteCode, String? password});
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
  bool get supportsLogin => false;

  @override
  final ValueNotifier<String?> loggedInExpertId = ValueNotifier<String?>(null);

  @override
  bool canManage(String expertId) => true;

  @override
  Future<List<Expert>> fetchExperts() async {
    await _latency();
    return List<Expert>.of(_experts);
  }

  @override
  Future<List<Review>> fetchReviews(String expertId) async {
    await _latency();
    return List<Review>.of(_find(expertId).reviews);
  }

  @override
  Future<void> signIn(String email, String password) async {
    throw const RepositoryException('A belépés csak az éles verzióban van.');
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<void> sendPasswordReset(String email) async {
    throw const RepositoryException('A belépés csak az éles verzióban van.');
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
  Future<void> deleteExpert(
    String id, {
    String? deleteCode,
    String? password,
  }) async {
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

/// Éles adatréteg: Firebase Authentication + Cloud Firestore + Cloud Storage.
///
/// Az adatbázis felépítése:
///   experts/{uid}                nyilvános profil (az azonosító a szakember uid-ja)
///   experts/{uid}/reviews/{uid}  értékelések (az azonosító az értékelő uid-ja,
///                                így egy felhasználó csak egyszer értékelhet)
///   expertsPrivate/{uid}         nem nyilvános adatok (e-mail, elfogadott ÁSZF)
///   Storage: experts/{uid}/...   a szakember képei
///
/// A szakemberek e-mail címmel és jelszóval lépnek be. Az ügyfelek névtelen
/// (anonymous) belépést kapnak, ez csak az értékeléshez kell, és nem kérdez
/// semmit. A hozzáférést a firestore.rules és a storage.rules védi.
class FirebaseExpertRepository implements ExpertRepository {
  FirebaseExpertRepository() {
    // A Firebase által küldött levelek (megerősítés, új jelszó) magyarul.
    unawaited(_auth.setLanguageCode('hu').catchError((_) {}));
    _auth.authStateChanges().listen(_onAuthChanged);
    _onAuthChanged(_auth.currentUser);
  }

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  @override
  final ValueNotifier<String?> loggedInExpertId = ValueNotifier<String?>(null);

  void _onAuthChanged(User? user) {
    loggedInExpertId.value = (user == null || user.isAnonymous)
        ? null
        : user.uid;
  }

  @override
  bool get isAdmin => false;

  @override
  bool get supportsLogin => true;

  @override
  bool canManage(String expertId) => loggedInExpertId.value == expertId;

  DocumentReference<Map<String, dynamic>> _expertRef(String id) =>
      _db.collection('experts').doc(id);

  /// Hibák lefordítása magyar, a felhasználónak megmutatható üzenetre.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RepositoryException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw RepositoryException(_authMessage(e));
    } on FirebaseException catch (e) {
      throw RepositoryException(_firebaseMessage(e));
    }
  }

  String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'Ezzel az e-mail címmel már regisztráltak.';
      case 'invalid-email':
        return 'Érvénytelen e-mail cím.';
      case 'weak-password':
        return 'A jelszó túl gyenge, válassz hosszabbat.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Hibás e-mail cím vagy jelszó.';
      case 'user-disabled':
        return 'Ez a fiók le van tiltva.';
      case 'too-many-requests':
        return 'Túl sok próbálkozás, várj egy kicsit, és próbáld újra.';
      case 'network-request-failed':
        return 'Nincs internetkapcsolat.';
      case 'requires-recent-login':
        return 'Biztonsági okból lépj be újra, és próbáld újra.';
      case 'operation-not-allowed':
        return 'Ez a belépési mód nincs bekapcsolva a Firebase-ben.';
      default:
        return 'Belépési hiba (${e.code}).';
    }
  }

  String _firebaseMessage(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
      case 'unauthorized':
      case 'unauthenticated':
        return 'Nincs jogosultságod ehhez a művelethez.';
      case 'unavailable':
      case 'network-request-failed':
        return 'Nincs internetkapcsolat, próbáld újra.';
      case 'not-found':
      case 'object-not-found':
        return 'A keresett adat nem található.';
      default:
        return 'Szerverhiba (${e.code}), próbáld újra.';
    }
  }

  /// A névtelen belépés az ügyfeleknek kell az értékeléshez.
  Future<User> _ensureUser() async {
    final current = _auth.currentUser;
    if (current != null) return current;
    final cred = await _guard(() => _auth.signInAnonymously());
    return cred.user!;
  }

  Expert _expertFromMap(String id, Map<String, dynamic> m) {
    int number(String key) => (m[key] as num?)?.toInt() ?? 0;
    List<String> texts(String key) =>
        ((m[key] as List?) ?? const []).map((e) => e.toString()).toList();
    DateTime? date(String key) {
      final v = m[key];
      return v is Timestamp ? v.toDate() : null;
    }

    return Expert(
      id: id,
      name: (m['name'] as String?) ?? '',
      prof: (m['prof'] as String?) ?? '',
      dists: texts('dists'),
      phone: (m['phone'] as String?) ?? '',
      email: '', // az e-mail cím nem nyilvános
      bio: (m['bio'] as String?) ?? '',
      avatar: (m['avatarUrl'] as String?) ?? '',
      badge: (m['badge'] as String?) ?? 'Új regisztrált',
      workPhotos: texts('workPhotos'),
      reviews: [],
      profileViews: number('profileViews'),
      callClicks: number('callClicks'),
      ratingSum: number('ratingSum'),
      ratingCount: number('ratingCount'),
      createdAt: date('createdAt'),
      paidUntil: date('paidUntil'),
    );
  }

  @override
  Future<List<Expert>> fetchExperts() => _guard(() async {
    final snap = await _db
        .collection('experts')
        .orderBy('createdAt', descending: true)
        .limit(300)
        .get();
    return snap.docs.map((d) => _expertFromMap(d.id, d.data())).toList();
  });

  @override
  Future<List<Review>> fetchReviews(String expertId) => _guard(() async {
    final snap = await _expertRef(expertId)
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    return snap.docs.map((d) {
      final m = d.data();
      return Review(
        authorName: (m['authorName'] as String?) ?? '',
        comment: (m['comment'] as String?) ?? '',
        rating: (m['rating'] as num?)?.toInt() ?? 0,
        date: (m['date'] as String?) ?? '',
      );
    }).toList();
  });

  Future<String> _upload(
    String uid,
    String name,
    String path,
    List<Reference> uploaded,
  ) async {
    final ref = _storage.ref('experts/$uid/$name.jpg');
    final isPng = path.toLowerCase().endsWith('.png');
    await ref.putFile(
      File(path),
      SettableMetadata(contentType: isPng ? 'image/png' : 'image/jpeg'),
    );
    uploaded.add(ref);
    return ref.getDownloadURL();
  }

  @override
  Future<RegistrationResult> register(NewExpertData d) => _guard(() async {
    final password = d.password;
    if (password == null || password.length < 8) {
      throw const RepositoryException('A jelszó legalább 8 karakter legyen.');
    }
    final email = d.email.trim();
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user!;
    final uid = user.uid;
    final uploaded = <Reference>[];
    try {
      final avatarUrl = await _upload(uid, 'avatar', d.avatarPath, uploaded);
      final photoUrls = <String>[];
      for (var i = 0; i < d.workPhotoPaths.length; i++) {
        photoUrls.add(
          await _upload(uid, 'work_$i', d.workPhotoPaths[i], uploaded),
        );
      }
      final bio = d.bio.isNotEmpty ? d.bio : 'Szakember leírása.';

      final batch = _db.batch();
      batch.set(_expertRef(uid), {
        'name': d.name,
        'prof': d.prof,
        'dists': d.dists,
        'phone': d.phone,
        'bio': bio,
        'avatarUrl': avatarUrl,
        'workPhotos': photoUrls,
        'badge': 'Új regisztrált',
        'ratingSum': 0,
        'ratingCount': 0,
        'profileViews': 0,
        'callClicks': 0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('expertsPrivate').doc(uid), {
        'email': email,
        'acceptedLegalVersion': d.acceptedLegalVersion,
        'acceptedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();

      // Megerősítő e-mail. Ha nem sikerül elküldeni, a regisztráció akkor is
      // érvényes marad.
      var verificationSent = false;
      try {
        await user.sendEmailVerification();
        verificationSent = true;
      } catch (_) {}

      final expert = Expert(
        id: uid,
        name: d.name,
        prof: d.prof,
        dists: List<String>.of(d.dists),
        phone: d.phone,
        email: '',
        bio: bio,
        avatar: avatarUrl,
        badge: 'Új regisztrált',
        workPhotos: photoUrls,
        reviews: [],
        createdAt: DateTime.now(),
      );
      return RegistrationResult(
        expert,
        null,
        verificationEmailSent: verificationSent,
      );
    } catch (_) {
      // Visszagörgetés: így az e-mail cím nem marad foglalt egy félkész profil
      // miatt.
      for (final ref in uploaded) {
        try {
          await ref.delete();
        } catch (_) {}
      }
      try {
        await user.delete();
      } catch (_) {}
      rethrow;
    }
  });

  @override
  Future<void> signIn(String email, String password) => _guard(() async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  });

  @override
  Future<void> signOut() => _guard(() async {
    await _auth.signOut();
  });

  @override
  Future<void> sendPasswordReset(String email) => _guard(() async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  });

  @override
  Future<void> deleteExpert(
    String id, {
    String? deleteCode,
    String? password,
  }) => _guard(() async {
    final user = _auth.currentUser;
    if (user == null || user.isAnonymous || user.uid != id) {
      throw const RepositoryException(
        'Csak a saját profilodat törölheted. Lépj be a fiókoddal!',
      );
    }
    final email = user.email;
    if (password == null || password.isEmpty || email == null) {
      throw const RepositoryException('Add meg a jelszavadat a törléshez.');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );

    final expertRef = _expertRef(id);
    final reviews = (await expertRef.collection('reviews').get()).docs;
    const chunk = 400;

    // Az első csomagban törlődik a profil is, a szabályok ezt várják az
    // értékelések törléséhez.
    final first = _db.batch();
    for (final r in reviews.take(chunk)) {
      first.delete(r.reference);
    }
    first.delete(expertRef);
    first.delete(_db.collection('expertsPrivate').doc(id));
    await first.commit();

    for (var i = chunk; i < reviews.length; i += chunk) {
      final batch = _db.batch();
      for (final r in reviews.skip(i).take(chunk)) {
        batch.delete(r.reference);
      }
      await batch.commit();
    }

    try {
      final files = await _storage.ref('experts/$id').listAll();
      for (final f in files.items) {
        await f.delete();
      }
    } catch (_) {}

    await user.delete();
  });

  @override
  Future<Expert> addReview(String expertId, Review review) => _guard(() async {
    final name = review.authorName.trim();
    final comment = review.comment.trim();
    if (name.isEmpty || comment.isEmpty) {
      throw const RepositoryException('Írd be a neved és a véleményed!');
    }
    if (review.rating < 1 || review.rating > 5) {
      throw const RepositoryException(
        'Az értékelés 1 és 5 csillag között lehet.',
      );
    }
    final user = await _ensureUser();
    if (user.uid == expertId) {
      throw const RepositoryException('A saját profilodat nem értékelheted.');
    }

    final expertRef = _expertRef(expertId);
    final reviewRef = expertRef.collection('reviews').doc(user.uid);

    final data = await _db.runTransaction<Map<String, dynamic>>((tx) async {
      final expertSnap = await tx.get(expertRef);
      final existing = await tx.get(reviewRef);
      if (!expertSnap.exists) {
        throw const RepositoryException('A szakember már nem található.');
      }
      if (existing.exists) {
        throw const RepositoryException('Ezt a szakembert már értékelted.');
      }
      final m = expertSnap.data()!;
      final newSum = ((m['ratingSum'] as num?)?.toInt() ?? 0) + review.rating;
      final newCount = ((m['ratingCount'] as num?)?.toInt() ?? 0) + 1;
      tx.set(reviewRef, {
        'authorName': name,
        'comment': comment,
        'rating': review.rating,
        'date': review.date,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(expertRef, {'ratingSum': newSum, 'ratingCount': newCount});
      return {...m, 'ratingSum': newSum, 'ratingCount': newCount};
    });
    return _expertFromMap(expertId, data);
  });

  @override
  Future<void> trackProfileView(String expertId) => _guard(() async {
    await _ensureUser();
    await _expertRef(expertId)
        .update({'profileViews': FieldValue.increment(1)});
  });

  @override
  Future<void> trackCall(String expertId) => _guard(() async {
    await _ensureUser();
    await _expertRef(expertId).update({'callClicks': FieldValue.increment(1)});
  });
}

// ---------------------------------------------------------------------------
// 4. SEGÉDEK
// ---------------------------------------------------------------------------

String formatDate(DateTime n) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}.${two(n.month)}.${two(n.day)}';
}

String formatToday() => formatDate(DateTime.now());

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

/// Teljes képernyős képnézegető: lapozható, két ujjal nagyítható.
void openPhotoViewer(BuildContext context, List<String> photos, int index) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PhotoViewerScreen(photos: photos, initialIndex: index),
    ),
  );
}

class PhotoViewerScreen extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;

  const PhotoViewerScreen({
    super.key,
    required this.photos,
    this.initialIndex = 0,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _controller;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_index + 1} / ${widget.photos.length}',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          return InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: SizedBox.expand(
              child: AppImage(path: widget.photos[i], fit: BoxFit.contain),
            ),
          );
        },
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
    repo.loggedInExpertId.addListener(_onAuthChange);
    _load();
  }

  @override
  void dispose() {
    repo.loggedInExpertId.removeListener(_onAuthChange);
    _searchController.dispose();
    super.dispose();
  }

  void _onAuthChange() {
    if (mounted) setState(() {});
  }

  Future<void> _openLogin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => LoginDialog(
        onSignIn: repo.signIn,
        onResetPassword: repo.sendPasswordReset,
      ),
    );
    if (ok == true && mounted) {
      showMessage(context, 'Sikeres belépés!', color: Colors.green);
    }
  }

  Future<void> _signOut() async {
    try {
      await repo.signOut();
      if (!mounted) return;
      showMessage(context, 'Kijelentkeztél.');
    } catch (e) {
      if (!mounted) return;
      showMessage(context, errorText(e), color: Colors.red);
    }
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
    final now = DateTime.now();
    final myId = repo.loggedInExpertId.value;
    return _experts.where((e) {
      // A lejárt próbaidejű profil rejtett, kivéve a tulajdonosnak.
      if (e.id != myId && !e.isVisibleAt(now)) return false;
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
      builder: (_) => RegistrationSheet(
        onSubmit: repo.register,
        requirePassword: repo.supportsLogin,
      ),
    );
    if (result == null || !mounted) return;
    await _load(silent: true);
    if (!mounted) return;
    final code = result.deleteCode;
    if (code != null) {
      await _showDeleteCode(code);
    } else {
      await _showRegistered(result.verificationEmailSent);
    }
  }

  Future<void> _showRegistered(bool verificationSent) {
    final String verifyText = verificationSent
        ? 'Küldtünk egy megerősítő e-mailt a megadott címre. Kattints a '
              'levélben lévő linkre (nézd meg a spam mappát is).\n\n'
        : '';
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sikeres regisztráció!'),
        content: Text(
          'A profilod elmentve, és be vagy jelentkezve.\n\n'
          '$verifyText'
          'Az első $kTrialDays nap ingyenes.\n\n'
          'Legközelebb a jobb felső belépés gombbal tudsz belépni az e-mail '
          'címeddel és a jelszavaddal. A profilodat belépve, a jelszavad '
          'megadásával törölheted.',
        ),
        actions: [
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
    );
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
          if (repo.supportsLogin)
            repo.loggedInExpertId.value == null
                ? IconButton(
                    icon: const Icon(Icons.login, color: Colors.white),
                    tooltip: 'Szakember belépés',
                    onPressed: _openLogin,
                  )
                : IconButton(
                    icon: const Icon(Icons.logout, color: Colors.white),
                    tooltip: 'Kijelentkezés',
                    onPressed: _signOut,
                  ),
          IconButton(
            icon: const Icon(Icons.description_outlined, color: Colors.white),
            tooltip: 'ÁSZF és adatvédelem',
            onPressed: () => openLegalScreen(context),
          ),
        ],
      ),
      // Nagy, felirattal ellátott lebegő gomb, hogy mindenki megtalálja.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.orange,
        foregroundColor: Colors.white,
        onPressed: _openRegistration,
        icon: const Icon(Icons.person_add),
        label: const Text(
          'Új szakember regisztrálása',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          _buildMembershipBanner(),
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

  /// A belépett szakember látja, meddig tart az ingyenes próbaidő, illetve
  /// az előfizetése.
  Widget _buildMembershipBanner() {
    final myId = repo.loggedInExpertId.value;
    if (myId == null) return const SizedBox.shrink();
    final mine = _experts.where((e) => e.id == myId);
    if (mine.isEmpty) return const SizedBox.shrink();
    final me = mine.first;
    final now = DateTime.now();

    String? text;
    var color = Colors.orange;
    if (me.isPaidAt(now)) {
      text = 'Az előfizetésed érvényes eddig: ${formatDate(me.paidUntil!)}.';
      color = Colors.green;
    } else {
      final trialEnd = me.trialEnds;
      if (trialEnd != null && now.isBefore(trialEnd)) {
        final days = trialEnd.difference(now).inDays + 1;
        text =
            'Az ingyenes próbaidőd ${formatDate(trialEnd)}-ig tart '
            '(még $days nap).'
            '${kEnforcePayment ? ' Utána havi $kMonthlyFeeHuf Ft a díj.' : ''}';
      } else if (kEnforcePayment) {
        text =
            'A próbaidőd lejárt, ezért a profilod most nem látszik a '
            'listában. A havi díj $kMonthlyFeeHuf Ft.';
        color = Colors.red;
      }
    }
    if (text == null) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: color.shade50,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: color.shade800,
        ),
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
              // Alul hely marad a lebegő gombnak.
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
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
    final count = expert.reviewCount;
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
  List<Review>? _reviews;
  String? _reviewsError;

  @override
  void initState() {
    super.initState();
    _loadReviews();
  }

  Future<void> _loadReviews() async {
    try {
      final list = await widget.repository.fetchReviews(_expert.id);
      if (!mounted) return;
      setState(() {
        _reviews = list;
        _reviewsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _reviewsError = errorText(e));
    }
  }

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
      await _loadReviews();
    }
  }

  Future<void> _delete() async {
    final usesPassword = widget.repository.supportsLogin;
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteExpertDialog(
        expertName: _expert.name,
        isAdmin: widget.repository.isAdmin,
        usesPassword: usesPassword,
        onSubmit: (secret) => widget.repository.deleteExpert(
          _expert.id,
          deleteCode: usesPassword ? null : secret,
          password: usesPassword ? secret : null,
        ),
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
                    ' (${e.reviewCount} értékelés)',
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
              if (widget.repository.canManage(e.id))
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
              if (_reviewsError != null)
                Text(
                  _reviewsError!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                )
              else if (_reviews == null)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_reviews!.isEmpty)
                const Text(
                  'Még nincs értékelés.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                )
              else
                ..._reviews!.map(_reviewCard),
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
          // Koppintásra teljes képernyőn megnyílik, nagyítható és lapozható.
          return GestureDetector(
            onTap: () => openPhotoViewer(context, e.workPhotos, index),
            child: Container(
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
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => openLegalScreen(context),
                child: const Text(
                  'Az értékelésre az ÁSZF szabályai vonatkoznak',
                  style: TextStyle(fontSize: 12),
                ),
              ),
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

  /// Igaz: a belépett szakember a jelszavával töröl (Firebase).
  /// Hamis: a regisztrációkor kapott törlési kóddal (helyi demó).
  final bool usesPassword;
  final Future<void> Function(String secret) onSubmit;

  const DeleteExpertDialog({
    super.key,
    required this.expertName,
    required this.isAdmin,
    required this.onSubmit,
    this.usesPassword = false,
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
                : widget.usesPassword
                ? 'A profilod, a képeid és az értékeléseid véglegesen '
                      'törlődnek. A megerősítéshez add meg a jelszavadat:'
                : 'Add meg a regisztrációkor kapott törlési kódot:',
          ),
          const SizedBox(height: 10),
          if (!widget.isAdmin)
            TextField(
              controller: _codeC,
              enabled: !_busy,
              obscureText: widget.usesPassword,
              autocorrect: !widget.usesPassword,
              textCapitalization: widget.usesPassword
                  ? TextCapitalization.none
                  : TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: widget.usesPassword
                    ? 'Jelszó'
                    : 'Törlési kód (pl. FM-XXXXXXXX)',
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

// --- Bejelentkezés (szakembereknek) -----------------------------------------

class LoginDialog extends StatefulWidget {
  final Future<void> Function(String email, String password) onSignIn;
  final Future<void> Function(String email) onResetPassword;

  const LoginDialog({
    super.key,
    required this.onSignIn,
    required this.onResetPassword,
  });

  @override
  State<LoginDialog> createState() => _LoginDialogState();
}

class _LoginDialogState extends State<LoginDialog> {
  final TextEditingController _emailC = TextEditingController();
  final TextEditingController _passC = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _emailC.dispose();
    _passC.dispose();
    super.dispose();
  }

  bool get _emailOk =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_emailC.text.trim());

  Future<void> _signIn() async {
    if (!_emailOk) {
      setState(() {
        _error = 'Add meg a regisztrációkor használt e-mail címet.';
        _info = null;
      });
      return;
    }
    if (_passC.text.isEmpty) {
      setState(() {
        _error = 'Add meg a jelszavadat.';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onSignIn(_emailC.text.trim(), _passC.text);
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

  Future<void> _resetPassword() async {
    if (!_emailOk) {
      setState(() {
        _error = 'Írd be fent az e-mail címedet, és utána kérj új jelszót.';
        _info = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.onResetPassword(_emailC.text.trim());
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info =
            'Ha ez az e-mail cím regisztrálva van, elküldtük a jelszó '
            'visszaállító levelet. Nézd meg a spam mappát is.';
      });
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
      title: const Text('Szakember belépés'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ügyfelként nem kell belépned. Ez csak a regisztrált '
              'szakembereknek kell, a saját profil kezeléséhez.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _emailC,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'E-mail cím'),
            ),
            TextField(
              controller: _passC,
              enabled: !_busy,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _busy ? null : _signIn(),
              decoration: const InputDecoration(labelText: 'Jelszó'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy ? null : _resetPassword,
                child: const Text(
                  'Elfelejtett jelszó',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: const TextStyle(color: Colors.red, fontSize: 13),
              ),
            if (_info != null)
              Text(
                _info!,
                style: const TextStyle(color: Colors.green, fontSize: 13),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Mégse'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
          ),
          onPressed: _busy ? null : _signIn,
          child: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Belépés'),
        ),
      ],
    );
  }
}

// --- Regisztráció ----------------------------------------------------------

class RegistrationSheet extends StatefulWidget {
  final Future<RegistrationResult> Function(NewExpertData data) onSubmit;

  /// Igaz (Firebase): a szakember jelszót is választ a belépéshez.
  final bool requirePassword;

  const RegistrationSheet({
    super.key,
    required this.onSubmit,
    this.requirePassword = false,
  });

  @override
  State<RegistrationSheet> createState() => _RegistrationSheetState();
}

class _RegistrationSheetState extends State<RegistrationSheet> {
  final TextEditingController _nameC = TextEditingController();
  final TextEditingController _phoneC = TextEditingController();
  final TextEditingController _emailC = TextEditingController();
  final TextEditingController _bioC = TextEditingController();
  final TextEditingController _passC = TextEditingController();
  final TextEditingController _pass2C = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _prof = kProfessions.first;
  final Set<String> _selectedDists = {};
  String? _avatarPath;
  final List<String> _workPhotos = [];
  bool _acceptedLegal = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameC.dispose();
    _phoneC.dispose();
    _emailC.dispose();
    _bioC.dispose();
    _passC.dispose();
    _pass2C.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool avatar}) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        // A profilkép kicsi (a listában apró körként látszik), így kevesebb
        // adatot kell letölteni, ami olcsóbb a tárhelyen is.
        maxWidth: avatar ? 600 : 1600,
        maxHeight: avatar ? 600 : null,
        imageQuality: avatar ? 80 : 85,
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
    if (_nameC.text.trim().length > 80) {
      return 'A név legfeljebb 80 karakter lehet!';
    }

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
    if (widget.requirePassword) {
      if (_passC.text.length < 8) {
        return 'A jelszó legalább 8 karakter legyen!';
      }
      if (_passC.text != _pass2C.text) {
        return 'A két jelszó nem egyezik!';
      }
    }
    if (!_acceptedLegal) {
      return 'A regisztrációhoz el kell fogadnod az ÁSZF-et és az '
          'adatvédelmi tájékoztatót!';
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
          acceptedLegalVersion: kLegalVersion,
          password: widget.requirePassword ? _passC.text : null,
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
              height: 220,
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
              decoration: InputDecoration(
                labelText: widget.requirePassword
                    ? 'E-mail cím (ezzel fogsz belépni)'
                    : 'Valódi E-mail cím',
              ),
            ),
            if (widget.requirePassword) ...[
              TextField(
                controller: _passC,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Jelszó (legalább 8 karakter)',
                ),
              ),
              TextField(
                controller: _pass2C,
                enabled: !_busy,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Jelszó még egyszer',
                ),
              ),
            ],
            TextField(
              controller: _bioC,
              enabled: !_busy,
              maxLength: 300,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Rövid leírás'),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _acceptedLegal,
              activeColor: Colors.orange,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _acceptedLegal = v ?? false),
              title: const Text(
                'Elolvastam és elfogadom az ÁSZF-et és az adatvédelmi '
                'tájékoztatót. Tudomásul veszem, hogy a nevem, telefonszámom, '
                'képeim és a profilom adatai az appban nyilvánosan megjelennek.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => openLegalScreen(context),
                icon: const Icon(Icons.description_outlined, size: 16),
                label: const Text(
                  'ÁSZF és adatvédelmi tájékoztató megnyitása',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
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

// ---------------------------------------------------------------------------
// 6. JOGI SZÖVEGEK (ÁSZF ÉS ADATVÉDELMI TÁJÉKOZTATÓ)
// ---------------------------------------------------------------------------
//
// FIGYELEM: ez általános minta, nem jogi tanács. Éles használat előtt töltsd ki
// a szolgáltatói adatokat (kProvider... konstansok a fájl tetején), és
// ellenőriztesd jogásszal. A díjakra és a fizetésre vonatkozó részeket a fizetés
// bevezetésekor ki kell egészíteni.

const String kProcessors =
    '[ADATFELDOLGOZÓK NEVE, PL. TÁRHELY- ÉS FIZETÉSI SZOLGÁLTATÓ]';

class LegalSection {
  final String title;
  final String body;
  const LegalSection(this.title, this.body);
}

void openLegalScreen(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const LegalScreen()));
}

final List<LegalSection> kTermsSections = [
  const LegalSection(
    'A szolgáltatásról',
    'A FixMester egy online szakember-kereső alkalmazás. Segít az ügyfeleknek '
        'szakembereket (például vízszerelőt, villanyszerelőt, festőt) találni a '
        'saját kerületükben. A szakemberek az appban bemutatkozó adatlapot '
        'hozhatnak létre, az ügyfelek pedig telefonon közvetlenül felvehetik '
        'velük a kapcsolatot.\n\n'
        'A FixMester nem vállalkozó, nem vállal munkát, és nem vesz részt az '
        'ügyfél és a szakember között létrejövő szerződésben. A munka '
        'megrendelése, az árban való megállapodás, a teljesítés és a számlázás '
        'kizárólag az ügyfél és a szakember ügye.',
  ),
  LegalSection(
    'A szolgáltató adatai',
    'Név: $kProviderName\n'
        'Székhely: $kProviderSeat\n'
        'Nyilvántartási szám: $kProviderRegNo\n'
        'Adószám: $kProviderTaxNo\n'
        'E-mail: $kContactEmail',
  ),
  const LegalSection(
    'Ki használhatja az appot',
    'Az app használatához betöltött 18. életév és cselekvőképesség szükséges. '
        'Az ügyfelek regisztráció nélkül kereshetnek szakembert és hívhatják őt. '
        'Szakemberként regisztrációval hozhatsz létre profilt.',
  ),
  const LegalSection(
    'Szakemberek regisztrációja',
    'A regisztrációkor csak valós, pontos adatot adhatsz meg, és csak a saját '
        'nevedben (vagy a vállalkozásod nevében) hozhatsz létre profilt.\n\n'
        'Te felelsz azért, hogy rendelkezel a tevékenységed végzéséhez szükséges '
        'jogosultságokkal (például vállalkozói igazolvány vagy cég, ahol kell: '
        'szakmai képesítés vagy engedély), és hogy a munkádról szabályosan '
        'számlát adsz, és az adókat megfizeted.\n\n'
        'A megadott név, telefonszám, kerületek, bemutatkozás és képek az '
        'appban nyilvánosan megjelennek.\n\n'
        'A profilodat a regisztrációkor kapott törlési kóddal bármikor '
        'törölheted. A kódot őrizd meg: ha elvész, a profil törlését a '
        '$kContactEmail címen kérheted, az adataid ellenőrzése után.',
  ),
  const LegalSection(
    'Tartalmi szabályok',
    'Tilos hamis vagy félrevezető adatot megadni (például nem létező '
        'végzettséget vagy más munkáit saját munkaként feltüntetni), valamint '
        'jogsértő, sértő, gyűlöletkeltő vagy szexuális tartalmat, továbbá '
        'kéretlen reklámot közzétenni.\n\n'
        'Csak olyan képet tölts fel, amelyhez jogod van, és amelyen más személy '
        'vagy ügyfél lakásának felismerhető részletei az ő hozzájárulása nélkül '
        'nem szerepelnek.\n\n'
        'A feltöltött szöveget és képeket a Szolgáltató kizárólag az app '
        'működtetéséhez, a profilod megjelenítéséhez használja fel.\n\n'
        'A szabályokat megszegő profilt vagy tartalmat a Szolgáltató '
        'eltávolíthatja.',
  ),
  LegalSection(
    'Értékelések',
    'Értékelést az írhat, aki ténylegesen igénybe vette a szakember '
        'szolgáltatását, és csak a saját, valós tapasztalatát írhatja le.\n\n'
        'Tilos saját magadat vagy a versenytársadat értékelni, hamis, sértő vagy '
        'jogsértő véleményt írni, értékelésért pedig ellenszolgáltatást adni '
        'vagy kérni.\n\n'
        'A Szolgáltató jelenleg nem ellenőrzi minden egyes értékelés '
        'valódiságát, ezért az értékelések csak tájékoztató jellegűek. A '
        'szabályokat sértő értékelést a Szolgáltató eltávolíthatja. Ha egy '
        'értékelést hamisnak vagy sértőnek tartasz, jelezd a $kContactEmail '
        'címen.',
  ),
  const LegalSection(
    'Felelősség',
    'A szakemberek adatait, képesítését és munkáik minőségét a Szolgáltató nem '
        'ellenőrzi, és a szakember által végzett munkáért, annak hibáiért, '
        'késedelméért vagy az árért nem felel. Az ügyfél és a szakember közötti '
        'szerződésből eredő igényeket (például jótállás, szavatosság, '
        'kártérítés) egymással szemben kell érvényesíteni.\n\n'
        'A Szolgáltató nem garantálja, hogy az app megszakítás és hiba nélkül '
        'működik.\n\n'
        'A Szolgáltató a felelősségét a jogszabályok által megengedett '
        'legnagyobb mértékben kizárja. Ez nem érinti a jogszabály által '
        'kizárhatatlan felelősséget, például a szándékosan okozott kárért, '
        'illetve az emberi élet, testi épség vagy egészség megsértésével okozott '
        'kárért való felelősséget.',
  ),
  const LegalSection(
    'Díjak',
    'Az app használata az ügyfelek számára díjmentes. A szakemberek számára a '
        'szolgáltatás a béta időszak alatt jelenleg díjmentes.\n\n'
        'Ha a Szolgáltató a szakembereknek díjat vezet be (például havi '
        'előfizetést), annak összegéről, a számlázás és a lemondás módjáról a '
        'fizetés előtt egyértelműen tájékoztatást ad, és díjat csak a szakember '
        'kifejezett jóváhagyása után számláz.',
  ),
  const LegalSection(
    'Béta jelleg és módosítások',
    'Az app béta verzió: a funkciók változhatnak, és hibák előfordulhatnak. A '
        'Szolgáltató az appot vagy annak egyes részeit módosíthatja, '
        'szüneteltetheti vagy megszüntetheti.\n\n'
        'Az ÁSZF módosításáról az appban tájékoztatunk, a hatályos változat '
        'verziószáma a szöveg tetején látható. Lényeges módosításnál a '
        'regisztrált szakemberektől újra elfogadást kérünk.',
  ),
  LegalSection(
    'Panaszkezelés, jogviták',
    'Panaszodat a $kContactEmail címen jelezheted, és igyekszünk 30 napon belül '
        'érdemben válaszolni.\n\n'
        'Fogyasztói jogvita esetén a fogyasztó a lakóhelye szerinti békéltető '
        'testülethez is fordulhat.\n\n'
        'Az ÁSZF-re és a szolgáltatásra a magyar jog az irányadó.',
  ),
];

final List<LegalSection> kPrivacySections = [
  LegalSection(
    'Az adatkezelő',
    'Az adatkezelő: $kProviderName (székhely: $kProviderSeat, e-mail: '
        '$kContactEmail).\n\n'
        'Az adatkezelés a természetes személyek személyes adatainak védelméről '
        'szóló (EU) 2016/679 rendelet (GDPR) és az információs önrendelkezési '
        'jogról és az információszabadságról szóló 2011. évi CXII. törvény '
        'szerint történik.',
  ),
  const LegalSection(
    'Milyen adatokat kezelünk',
    'Szakembereknél: név, szakma, kerületek, telefonszám, e-mail cím, '
        'bemutatkozó szöveg, profilkép, munkaképek, valamint az adatlap '
        'megtekintéseinek és a hívás gomb megnyomásainak száma.\n\n'
        'Értékelőknél: az általad megadott név, a csillagos értékelés, a '
        'vélemény szövege és a dátum.\n\n'
        'Az ügyfelek az értékelésen kívül nem adnak meg adatot. Az app nem kér '
        'helyadatot, és nem fér hozzá a névjegyzékedhez. A galériából csak azokat '
        'a képeket olvassa be, amelyeket te választasz ki. A hívás gomb a '
        'telefon tárcsázóját nyitja meg, a hívás tartalmáról az app nem tud.',
  ),
  const LegalSection(
    'Mi jelenik meg nyilvánosan',
    'A szakember neve, szakmája, kerületei, telefonszáma, bemutatkozása, '
        'profilképe és munkaképei, valamint az értékelések (az értékelő neve, '
        'csillagai és szövege) az appot használó bárki számára láthatók. A '
        'szakember e-mail címe nem jelenik meg a profilon.',
  ),
  const LegalSection(
    'Az adatkezelés célja és jogalapja',
    '• Profil létrehozása és megjelenítése az appban: szerződés teljesítése '
        '(GDPR 6. cikk (1) b)), valamint a nyilvános megjelenítéshez adott '
        'hozzájárulásod (6. cikk (1) a)).\n'
        '• Értékelések megjelenítése: hozzájárulásod (6. cikk (1) a)).\n'
        '• Megtekintési és hívási statisztika, az app működtetése és fejlesztése: '
        'a Szolgáltató jogos érdeke (6. cikk (1) f)).\n'
        '• Kapcsolattartás, panaszkezelés: jogos érdek, illetve jogi '
        'kötelezettség.\n\n'
        'A hozzájárulásodat bármikor visszavonhatod, ez nem érinti a '
        'visszavonás előtti adatkezelés jogszerűségét.',
  ),
  const LegalSection(
    'Meddig őrizzük az adatokat',
    'A profil adatait a profil törléséig, az értékeléseket az értékelt '
        'szakember profiljának törléséig vagy az értékelés eltávolításáig '
        'kezeljük. A törlés után az adatokat haladéktalanul töröljük, kivéve, ha '
        'jogszabály (például számviteli szabály) megőrzésre kötelez.',
  ),
  const LegalSection(
    'Kinek adjuk át az adatokat',
    'Az adatokat nem adjuk el, és reklámcélra nem adjuk át. Az app '
        'működtetéséhez adatfeldolgozókat vehetünk igénybe (például tárhely- és '
        'szerverszolgáltatót, e-mail-küldő és fizetési szolgáltatót). '
        'Adatfeldolgozók: $kProcessors\n\n'
        'Ha az adatok az Európai Gazdasági Térségen kívülre kerülnek, erről '
        'külön tájékoztatást adunk.',
  ),
  LegalSection(
    'A te jogaid',
    'Kérheted, hogy tájékoztassunk az adataid kezeléséről, hozzáférhess a '
        'rólad tárolt adatokhoz, kijavítsuk vagy töröljük őket, korlátozzuk a '
        'kezelésüket, kérheted az adataid hordozhatóságát, és tiltakozhatsz a '
        'jogos érdeken alapuló kezelés ellen. Kérésedet a $kContactEmail '
        'címen add le, és legkésőbb egy hónapon belül válaszolunk. A saját '
        'profilodat a törlési kóddal bármikor törölheted az appban.\n\n'
        'Panasz esetén a Nemzeti Adatvédelmi és Információszabadság '
        'Hatósághoz (NAIH, 1055 Budapest, Falk Miksa utca 9-11., naih.hu) '
        'fordulhatsz, vagy bírósághoz is fordulhatsz.',
  ),
  const LegalSection(
    'Adatbiztonság',
    'Az adatok védelme érdekében megfelelő technikai és szervezési '
        'intézkedéseket alkalmazunk. Őrizd meg biztonságban a regisztrációkor '
        'kapott törlési kódot, mert azzal bárki törölheti a profilodat.',
  ),
  const LegalSection(
    'Gyermekek',
    'Az app 18 év felettieknek készült, kiskorúaktól tudatosan nem gyűjtünk '
        'adatot.',
  ),
  LegalSection(
    'Módosítás',
    'Az adatvédelmi tájékoztatót módosíthatjuk. A mindenkor hatályos változat '
        'az appban érhető el, a verzió dátuma: $kLegalVersion.',
  ),
];

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          title: const Text('Jogi tudnivalók'),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'ÁSZF'),
              Tab(text: 'Adatvédelem'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _LegalPage(
              title: 'Általános Szerződési Feltételek',
              sections: kTermsSections,
            ),
            _LegalPage(
              title: 'Adatvédelmi tájékoztató',
              sections: kPrivacySections,
            ),
          ],
        ),
      ),
    );
  }
}

class _LegalPage extends StatelessWidget {
  final String title;
  final List<LegalSection> sections;

  const _LegalPage({required this.title, required this.sections});

  @override
  Widget build(BuildContext context) {
    final showWarning = kDebugMode && legalPlaceholdersLeft;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (showWarning)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              border: Border.all(color: Colors.red.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'FEJLESZTŐI FIGYELMEZTETÉS: a szolgáltatói adatok még nincsenek '
              'kitöltve (kProvider... konstansok a main.dart tetején). Éles '
              'kiadás előtt töltsd ki őket! Ez az üzenet csak debug módban '
              'látszik.',
              style: TextStyle(color: Colors.red, fontSize: 12.5),
            ),
          ),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          'Verzió: $kLegalVersion',
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < sections.length; i++) ...[
          Text(
            '${i + 1}. ${sections[i].title}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            sections[i].body,
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 18),
        ],
      ],
    );
  }
}
