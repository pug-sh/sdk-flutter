import 'connect_transport.dart';

/// The package of a Connect procedure:
/// `/sdk.events.v1.EventsService/BatchCreate` is in `sdk.events.v1`.
String packageOf(String procedure) {
  final service = procedure.substring(1, procedure.lastIndexOf('/'));
  return service.substring(0, service.lastIndexOf('.'));
}

/// The package that track, the automatic events and flush send through.
final String eventsPackage = packageOf(batchCreateProcedure);

/// The package that identify sends through.
final String profilesPackage = packageOf(identifyProcedure);
