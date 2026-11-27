import 'dart:async';
import 'dart:io';

import 'package:climapp_cc20262/src/models/weather_forecast_model.dart';
import 'package:climapp_cc20262/src/services/database_service.dart';
import 'package:climapp_cc20262/src/services/device_info_service.dart';
import 'package:climapp_cc20262/src/services/weather_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

class ListCityController extends ChangeNotifier {
  ListCityController({
    required this.deviceInfoService,
    required this.weatherService,
    required this.databaseService,
  }) {
    _initConnectivityListener();
  }

  final WeatherService weatherService;
  final DeviceInfoService deviceInfoService;
  final DatabaseService databaseService;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  String _deviceCountry = '';
  String get deviceCountry => _deviceCountry;

  List<WeatherForecastModel> allCities = [];
  List<WeatherForecastModel> filteredCities = [];

  bool isLoading = true;
  String errorMessage = '';
  bool get hasError => errorMessage.isNotEmpty;

  // Variáveis para o GPS.
  WeatherForecastModel? gpsCityWeather;
  bool isGpsLoading = false;

  final listCitySearch = [
    'Aracaju,SE',
    'Itabaiana,SE',
    'Salvador,BA',
    'Curitiba,PR',
  ];

  // Monitora a rede em tempo real.
  void _initConnectivityListener() {
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      if (results.contains(ConnectivityResult.none)) {
        // Sem internet: só mostra erro se não houver cidades carregadas.
        if (allCities.isEmpty && !isLoading) {
          errorMessage = 'Sua conexão com a internet caiu!';
          notifyListeners();
        }
      } else {
        // Internet voltou: tenta atualizar os dados.
        if (!isLoading && (hasError || allCities.isEmpty)) {
          loadCities();
        }
      }
    });
  }

  Future<void> loadCities() async {
    isLoading = true;
    errorMessage = '';
    notifyListeners();

    try {
      _deviceCountry = await deviceInfoService.getDeviceCountry();

      // Busca os dados atualizados na API.
      allCities = await weatherService.getWeatherForecast(listCitySearch);
      filteredCities = List.from(allCities);

      // Salva cada cidade e suas previsões no SQLite.
      for (final city in allCities) {
        final cityId = await databaseService.saveWeather(city);

        await databaseService.saveForecasts(cityId, city.forecast);
      }
    } catch (e) {
      debugPrint('Erro ao consultar a API ou salvar dados: $e');

      try {
        // Tenta recuperar as cidades salvas no SQLite.
        final savedCities = await databaseService.getSavedCities();

        if (savedCities.isNotEmpty) {
          allCities = savedCities;
          filteredCities = List.from(savedCities);
          errorMessage = '';

          debugPrint('Cidades recuperadas do banco SQLite.');
        } else {
          errorMessage = 'Sem conexão com a internet e sem dados salvos.';
        }
      } catch (databaseError) {
        errorMessage = 'Não foi possível recuperar os dados salvos.';
        debugPrint('Erro ao consultar SQLite: $databaseError');
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  // Busca o clima da localização atual via GPS.
  Future<void> loadWeatherByGps() async {
    isGpsLoading = true;
    errorMessage = '';
    notifyListeners();

    try {
      gpsCityWeather = await weatherService.getWeatherByCurrentLocation();
    } on TimeoutException catch (e) {
      errorMessage = e.message ?? 'A conexão demorou muito para responder.';
    } on HttpException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isGpsLoading = false;
      notifyListeners();
    }
  }

  void filterCities(String query) {
    if (query.isEmpty) {
      filteredCities = List.from(allCities);
    } else {
      filteredCities = allCities
          .where(
            (city) => city.cityName.toLowerCase().contains(query.toLowerCase()),
          )
          .toList();
    }

    notifyListeners();
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}
