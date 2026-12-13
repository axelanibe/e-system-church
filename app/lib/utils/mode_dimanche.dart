/// Mode dimanche des accueils, lot 1. Jour réel par défaut,
/// date injectée en test. Dimanche seulement, jamais deviné.
bool estDimanche([DateTime? date]) =>
    (date ?? DateTime.now()).weekday == DateTime.sunday;
