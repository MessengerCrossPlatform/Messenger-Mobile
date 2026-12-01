class PresenceSnapshot {
  final Set<int> online;
  final Map<int, DateTime?> lastSeen;

  const PresenceSnapshot({required this.online, required this.lastSeen});
}
