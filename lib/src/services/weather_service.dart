import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:climapp_cc20262/src/enums/enviroments_enum.dart';
import 'package:climapp_cc20262/src/models/weather_forecast_model.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class WeatherService {
  // Método original para buscar por lista de cidades
  Future<List<WeatherForecastModel>> getWeatherForecast(
    List<String> listCitySearch,
  ) async {
    final enumEnv = EnviromentEnum.constants;
    final List<WeatherForecastModel> listCity = [];

    for (var city in listCitySearch) {
      try {
        final uri =
            '${enumEnv.API_BASE_URL}?key=${enumEnv.API_KEY}&city_name=$city';

        final response = await http
            .get(Uri.parse(uri))
            .timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                throw TimeoutException(
                  "A conexão demorou muito para responder.",
                );
              },
            );

        if (response.statusCode == 200) {
          final jsonDecoded = jsonDecode(response.body)['results'];
          final model = WeatherForecastModel.fromJson(jsonDecoded);
          listCity.add(model);
        } else {
          throw HttpException(
            'Falha na resposta do servidor HGBrasil. Código: ${response.statusCode}',
          );
        }
      } on SocketException {
        throw const HttpException('Sem conexão com a internet.');
      } on http.ClientException {
        throw const HttpException('Sem conexão com a internet.');
      }
    }
    return listCity;
  }

  // Novo método para buscar o clima usando a localização atual (GPS)
  Future<WeatherForecastModel?> getWeatherByCurrentLocation() async {
    try {
      // 1. Verifica se o GPS está ativado
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('O serviço de localização (GPS) está desativado.');
      }

      // 2. Verifica e solicita permissão de localização
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Permissão de localização negada.');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception(
          'Permissões negadas permanentemente. Altere nas configurações.',
        );
      }

      // 3. Captura latitude e longitude atuais
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      final enumEnv = EnviromentEnum.constants;

      // 4. Monta a URL utilizando lat e lon da API da HG Brasil
      final uri =
          '${enumEnv.API_BASE_URL}?key=${enumEnv.API_KEY}&lat=${position.latitude}&lon=${position.longitude}';

      final response = await http
          .get(Uri.parse(uri))
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              throw TimeoutException("A conexão demorou muito para responder.");
            },
          );

      if (response.statusCode == 200) {
        final jsonDecoded = jsonDecode(response.body)['results'];
        return WeatherForecastModel.fromJson(jsonDecoded);
      } else {
        throw HttpException(
          'Falha na resposta do servidor HGBrasil. Código: ${response.statusCode}',
        );
      }
    } on SocketException {
      throw const HttpException('Sem conexão com a internet.');
    } on http.ClientException {
      throw const HttpException('Sem conexão com a internet.');
    }
  }
}
