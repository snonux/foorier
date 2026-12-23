#include <cstdio>
#include <cstring>
#include <unistd.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // Answered before GTK starts, so it works without a display.
  for (int i = 1; i < argc; i++) {
    if (strcmp(argv[i], "--version") == 0) {
      printf("foorier %s\n", APP_VERSION);
      return 0;
    }
  }
  MyApplication* app = my_application_new();
  int status = g_application_run(G_APPLICATION(app), argc, argv);
  // Leave without running the libraries' exit handlers: Flutter's raster
  // thread can still be compiling a shader in the GL driver, and tearing EGL
  // down under it segfaults (seen in ComicRedr, which has this too).
  fflush(stdout);
  fflush(stderr);
  _exit(status);
}
