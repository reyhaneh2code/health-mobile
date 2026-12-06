/// What the signed-in user may use. Every API group needs a token ability
/// and a Spatie permission; the app only cares about the combination.
enum Capability {
  /// Notifications: always granted by the backend.
  notifications,

  /// `view_assigned_tickets` or `view_all_tickets`.
  ticketsRead,

  /// `create_ticket`.
  ticketsCreate,

  /// `manage_unit_tickets` (edit, assign, status).
  ticketsManage,

  /// `calendar`.
  todos,

  /// `manage_hardware`.
  hardware,

  /// `view_hr_dashboard`.
  hr,

  /// `map` or `bw`.
  map,
}

/// Immutable set of [Capability] values.
class Capabilities {
  const Capabilities(this.granted, {this.isPartial = false});

  /// Nothing granted: signed out, or the probe has not finished.
  static const none = Capabilities({});

  /// Only what everyone has.
  static const baseline = Capabilities({Capability.notifications});

  final Set<Capability> granted;

  /// True when a probe could not decide for some module (offline, 5xx) and
  /// the module was allowed optimistically; the server still enforces 403.
  final bool isPartial;

  bool can(Capability c) => granted.contains(c);

  bool get canSeeTickets =>
      can(Capability.ticketsRead) || can(Capability.ticketsCreate);

  @override
  String toString() => 'Capabilities($granted, partial: $isPartial)';
}
