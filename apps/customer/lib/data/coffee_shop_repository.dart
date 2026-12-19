import 'package:latlong2/latlong.dart';

import '../models/coffee_shop.dart';

/// Partner coffee shops. This one serves sample data around central Almaty
/// (tests, `--dart-define=SAMPLE_DATA=true`);
/// [SupabaseCoffeeShopRepository] is the real one.
class CoffeeShopRepository {
  Future<List<CoffeeShop>> fetchShops() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return _sampleShops;
  }
}

final _sampleShops = <CoffeeShop>[
  CoffeeShop(
    id: 'zerno',
    name: 'Зерно',
    address: 'пр. Абая, 44',
    location: LatLng(43.2405, 76.9370),
    rating: 4.8,
    opensAtHour: 8,
    closesAtHour: 22,
    description:
        'Небольшая кофейня с собственной обжаркой. Светлые зёрна, '
        'фильтр-кофе и домашняя выпечка.',
    includedDrinks: ['Эспрессо', 'Американо', 'Капучино', 'Латте', 'Фильтр'],
  ),
  CoffeeShop(
    id: 'utro',
    name: 'Утро на Панфилова',
    address: 'ул. Панфилова, 98',
    location: LatLng(43.2565, 76.9440),
    rating: 4.6,
    opensAtHour: 7,
    closesAtHour: 21,
    description:
        'Открываемся раньше всех — идеальное место, чтобы взять кофе '
        'по дороге на работу.',
    includedDrinks: ['Эспрессо', 'Американо', 'Капучино', 'Латте', 'Раф'],
  ),
  CoffeeShop(
    id: 'lab',
    name: 'Лаборатория кофе',
    address: 'ул. Кабанбай батыра, 83',
    location: LatLng(43.2460, 76.9520),
    rating: 4.9,
    opensAtHour: 9,
    closesAtHour: 23,
    description:
        'Спешелти-кофе, альтернативные способы заваривания и бариста, '
        'которые с удовольствием расскажут о каждом зерне.',
    includedDrinks: ['Эспрессо', 'Капучино', 'Флэт уайт', 'Воронка V60'],
  ),
  CoffeeShop(
    id: 'books',
    name: 'Кофе и книги',
    address: 'ул. Толе би, 59',
    location: LatLng(43.2530, 76.9290),
    rating: 4.7,
    opensAtHour: 8,
    closesAtHour: 20,
    description:
        'Тихая кофейня-библиотека: можно взять книгу с полки и остаться '
        'на пару часов.',
    includedDrinks: ['Американо', 'Капучино', 'Латте', 'Чай'],
  ),
  CoffeeShop(
    id: 'gory',
    name: 'Горный кофе',
    address: 'пр. Достык, 128',
    location: LatLng(43.2290, 76.9580),
    rating: 4.5,
    opensAtHour: 7,
    closesAtHour: 22,
    description: 'Просторная кофейня с террасой и видом на горы.',
    includedDrinks: ['Эспрессо', 'Американо', 'Капучино', 'Латте', 'Какао'],
  ),
  CoffeeShop(
    id: 'obzharka',
    name: 'Обжарка',
    address: 'ул. Жибек Жолы, 50',
    location: LatLng(43.2600, 76.9410),
    rating: 4.4,
    opensAtHour: 8,
    closesAtHour: 24,
    description: 'Работаем до полуночи. Кофе, десерты и настольные игры.',
    includedDrinks: ['Эспрессо', 'Американо', 'Капучино', 'Раф'],
  ),
  CoffeeShop(
    id: 'dve-chashki',
    name: 'Две чашки',
    address: 'ул. Сатпаева, 22',
    location: LatLng(43.2365, 76.9300),
    rating: 4.6,
    opensAtHour: 8,
    closesAtHour: 21,
    description: 'Уютная кофейня рядом с университетом.',
    includedDrinks: ['Американо', 'Капучино', 'Латте', 'Флэт уайт'],
  ),
  CoffeeShop(
    id: 'tau',
    name: 'Эспрессо-бар «Тау»',
    address: 'ул. Байзакова, 280',
    location: LatLng(43.2330, 76.9140),
    rating: 4.3,
    opensAtHour: 7,
    closesAtHour: 19,
    description: 'Быстрый эспрессо-бар: кофе с собой за пару минут.',
    includedDrinks: ['Эспрессо', 'Американо', 'Капучино'],
  ),
];
