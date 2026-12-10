enum PageState {
  loading("Loading"),
  loaded("Loaded"),
  error("Error"),
  offline("Offline"),
  empty("Empty");

  const PageState(this.state);
  final String state;

  bool get hasError => this == error || this == offline;
}
