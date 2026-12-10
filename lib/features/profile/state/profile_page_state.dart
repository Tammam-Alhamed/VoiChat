enum ProfilePageState {
  loading("Loading"),
  loaded("Loaded"),
  error("Error"),
  offline("Offline"),
  empty("Empty"),
  blocked("Blocked"),
  banned("Banned");

  const ProfilePageState(this.state);
  final String state;

  bool get hasError => this == error || this == offline;
}
