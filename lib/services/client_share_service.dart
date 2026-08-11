import 'package:share_plus/share_plus.dart';

class ClientShareService {
  Future<void> shareClient({
    required String businessName,
    required String clientName,
    required String lastNameP,
    required String lastNameM,
    required String street,
    required String street1,
    required String street2,
    required String colony,
    required String postalCode,
    required String number,
    required int? frequency,
    required bool fridge,
    required bool display,
    required bool cooler,
    required bool tables,
    required String externalId,
    required String observations,
    required double latitude,
    required double longitude,
  }) async {
    final message =
        '''
NUEVO CLIENTE - TERRITORIO ATLAS

NEGOCIO:
$businessName

CLIENTE:
$clientName $lastNameP $lastNameM

DIRECCIÓN
Calle: $street
Número: $number

Entre calles:
$street1
$street2

Colonia: $colony
Código Postal: $postalCode

FRECUENCIA:
$frequency

EQUIPAMIENTO
Enfriador: ${fridge ? 'SI' : 'NO'}
Exhibidor: ${display ? 'SI' : 'NO'}
Hielera: ${cooler ? 'SI' : 'NO'}
Mesas: ${tables ? 'SI' : 'NO'}

ID OFICIAL:
$externalId

OBSERVACIONES:
$observations

COORDENADAS
Lat: $latitude
Lng: $longitude

MAPA
https://maps.google.com/?q=$latitude,$longitude

Enviado desde Territorio Atlas
''';

    await Share.share(message);
  }
}
