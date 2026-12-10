; Replaces nvim-treesitter's XML injections (no `; extends`, and this config is first on the runtimepath), keeping only
; comments. Its SVG <style>/<script> and phpMyAdmin <pma:table> injections match every element with content and are
; `injection.combined`, so each reparse ran them over the whole document: about 1.6 s per edit in a 5 MB XML file.
((Comment) @injection.content
  (#set! injection.language "comment"))
