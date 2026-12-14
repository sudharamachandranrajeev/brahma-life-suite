// Drives flutter_secure_storage_linux's own SecretStorage (Secret.hpp, from
// the plugin version core resolves) the way the plugin does:
//   harness write KEY VALUE   stores one value into the app's JSON entry
//   harness read KEY          prints the value, exit 3 when it is gone
#include "Secret.hpp"
#include <cstdio>
#include <cstring>

static SecretStorage keyring;

int main(int argc, char **argv) {
  keyring.setLabel("dev.brahma.keyringtest/FlutterSecureStorage");
  keyring.addAttribute("account", "dev.brahma.keyringtest.secureStorage");
  try {
    if (argc == 4 && strcmp(argv[1], "write") == 0) {
      return keyring.addItem(argv[2], argv[3]) ? 0 : 2;
    }
    if (argc == 3 && strcmp(argv[1], "read") == 0) {
      std::string v = keyring.getItem(argv[2]);
      if (v.empty()) return 3;
      fputs(v.c_str(), stdout);
      return 0;
    }
  } catch (const std::exception &e) {
    fprintf(stderr, "%s\n", e.what());
    return 4;
  }
  fprintf(stderr, "usage: harness write KEY VALUE | read KEY\n");
  return 1;
}
