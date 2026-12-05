/* Nearest point search for Maji Watch. No libc needed, so it compiles to a tiny WebAssembly file.
   Build:  clang --target=wasm32 -O2 -nostdlib -Wl,--no-entry -Wl,--export-all -o nearest.wasm nearest.c
   Or:     emcc nearest.c -O2 -o nearest.wasm --no-entry -sSTANDALONE_WASM -sEXPORTED_FUNCTIONS=_nearest,_buffer
   Put nearest.wasm next to index.html. If it is missing, the page uses JavaScript instead. */
static double buf[4096]; /* lat,lng pairs, up to 2048 points */

double *buffer(void) { return buf; }

/* Flat-earth distance is accurate enough over a few kilometres. coslat = cos(user latitude), passed from JS. */
int nearest(int n, double lat, double lng, double coslat) {
  int best = 0;
  double bestd = 1e18;
  for (int i = 0; i < n; i++) {
    double dy = buf[2*i] - lat;
    double dx = (buf[2*i+1] - lng) * coslat;
    double d = dx*dx + dy*dy;
    if (d < bestd) { bestd = d; best = i; }
  }
  return best;
}
