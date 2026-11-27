import 'package:climapp_cc20262/src/models/weather_forecast_model.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseService {
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) {
      return _database!;
    }

    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final databasePath = await getDatabasesPath();
    final path = join(databasePath, 'climapp.db');

    return await openDatabase(
      path,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cities (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            city_name TEXT NOT NULL,
            country TEXT NOT NULL,
            temp TEXT NOT NULL,
            date TEXT NOT NULL,
            time TEXT NOT NULL,
            description TEXT NOT NULL,
            currently TEXT NOT NULL,
            humidity TEXT NOT NULL,
            wind_speedy TEXT NOT NULL,
            condition_slug TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE forecast (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            city_id INTEGER NOT NULL,
            date TEXT NOT NULL,
            weekday TEXT NOT NULL,
            min INTEGER NOT NULL,
            max INTEGER NOT NULL,
            moon_phase TEXT,
            FOREIGN KEY (city_id) REFERENCES cities (id)
              ON DELETE CASCADE
          )
        ''');

        await db.execute('''
          CREATE UNIQUE INDEX idx_cities_name_country
          ON cities (city_name, country)
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // Transfere previsões das cidades duplicadas
          // para o registro mais antigo de cada cidade.
          await db.execute('''
            INSERT INTO forecast (
              city_id, date, weekday, min, max, moon_phase
            )
            SELECT
              kept_city.id,
              f.date,
              f.weekday,
              f.min,
              f.max,
              f.moon_phase
            FROM forecast AS f
            INNER JOIN cities AS duplicate_city
              ON duplicate_city.id = f.city_id
            INNER JOIN cities AS kept_city
              ON kept_city.city_name = duplicate_city.city_name
              AND kept_city.country = duplicate_city.country
            WHERE duplicate_city.id <> kept_city.id
              AND kept_city.id = (
                SELECT MIN(id)
                FROM cities
                WHERE city_name = duplicate_city.city_name
                  AND country = duplicate_city.country
              )
              AND NOT EXISTS (
                SELECT 1
                FROM forecast AS existing
                WHERE existing.city_id = kept_city.id
                  AND existing.date = f.date
              )
          ''');

          // Remove as cidades duplicadas.
          await db.execute('''
            DELETE FROM cities
            WHERE id NOT IN (
              SELECT MIN(id)
              FROM cities
              GROUP BY city_name, country
            )
          ''');

          // Impede novas duplicações.
          await db.execute('''
            CREATE UNIQUE INDEX idx_cities_name_country
            ON cities (city_name, country)
          ''');
        }
      },
    );
  }

  // Salva os dados climáticos e retorna o ID da cidade.
  Future<int> saveWeather(WeatherForecastModel weather) async {
    final db = await database;

    final cityData = {
      'city_name': weather.cityName,
      'country': weather.country,
      'temp': weather.temp,
      'date': weather.date,
      'time': weather.time,
      'description': weather.description,
      'currently': weather.currently,
      'humidity': weather.humidity,
      'wind_speedy': weather.windSpeedy,
      'condition_slug': weather.conditionSlug,
    };

    // Tenta inserir. Se a cidade já existir, ignora a duplicação.
    final insertedId = await db.insert(
      'cities',
      cityData,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );

    if (insertedId > 0) {
      return insertedId;
    }

    // Se já existir, atualiza os dados.
    final existingCity = await db.query(
      'cities',
      columns: ['id'],
      where: 'city_name = ? AND country = ?',
      whereArgs: [weather.cityName, weather.country],
      limit: 1,
    );

    final cityId = existingCity.first['id'] as int;

    await db.update('cities', cityData, where: 'id = ?', whereArgs: [cityId]);

    return cityId;
  }

  // Recupera as cidades e suas previsões.
  Future<List<WeatherForecastModel>> getSavedCities() async {
    final db = await database;

    final cities = await db.query('cities');

    final List<WeatherForecastModel> savedCities = [];

    for (final city in cities) {
      final forecasts = await db.query(
        'forecast',
        where: 'city_id = ?',
        whereArgs: [city['id']],
      );

      final forecastList = forecasts.map((item) {
        return ForecastItemModel(
          date: item['date'] as String,
          weekday: item['weekday'] as String,
          min: item['min'] as int,
          max: item['max'] as int,
          moonPhase: item['moon_phase'] as String? ?? 'new',
        );
      }).toList();

      savedCities.add(
        WeatherForecastModel(
          cityName: city['city_name'] as String,
          country: city['country'] as String,
          temp: city['temp'] as String,
          date: city['date'] as String,
          time: city['time'] as String,
          description: city['description'] as String,
          currently: city['currently'] as String,
          humidity: city['humidity'] as String,
          windSpeedy: city['wind_speedy'] as String,
          conditionSlug: city['condition_slug'] as String,
          forecast: forecastList,
        ),
      );
    }

    return savedCities;
  }

  // Salva as previsões de uma cidade.
  Future<void> saveForecasts(
    int cityId,
    List<ForecastItemModel> forecasts,
  ) async {
    final db = await database;

    await db.transaction((transaction) async {
      await transaction.delete(
        'forecast',
        where: 'city_id = ?',
        whereArgs: [cityId],
      );

      for (final forecast in forecasts) {
        await transaction.insert('forecast', {
          'city_id': cityId,
          'date': forecast.date,
          'weekday': forecast.weekday,
          'min': forecast.min,
          'max': forecast.max,
          'moon_phase': forecast.moonPhase,
        });
      }
    });
  }
}
