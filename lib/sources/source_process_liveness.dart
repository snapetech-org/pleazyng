// Native source databases do not run in a browser. Keep unsupported process
// probes conservative when this library is part of a web dependency graph.
int get sourceProcessId => 1;
bool sourceProcessMayBeAlive(int process) => true;
