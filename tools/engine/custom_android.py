# Perfil de compilação enxuto do motor Godot para os templates Android da Estante.
#
# Uso (via tools/build_engine_templates.ps1):
#   scons platform=android target=template_release arch=arm64 profile=tools/engine/custom_android.py
#
# Princípio: o app é 100% UI 2D (Control) com renderer gl_compatibility.
# Tudo que não é usado é removido do binário nativo (libgodot_android.so),
# que é responsável por quase todo o tamanho do APK.

# Otimização para tamanho + LTO completo (link-time optimization).
optimize = "size_extra"
lto = "full"
production = "yes"
deprecated = "no"

# Recursos de motor não utilizados por jogos 2D de UI.
disable_3d = "yes"
disable_physics_3d = "yes"
disable_navigation_2d = "yes"
disable_navigation_3d = "yes"
disable_xr = "yes"
disable_advanced_gui = "yes"

# Renderização: apenas OpenGL ES 3 (gl_compatibility). Vulkan fica de fora.
vulkan = "no"
use_volk = "no"
opengl3 = "yes"

# Drivers/bibliotecas sem uso no Android para este app.
accesskit = "no"
sdl = "no"
minizip = "no"

# Módulos: desliga todos e liga explicitamente apenas os necessários.
modules_enabled_by_default = "no"
module_gdscript_enabled = "yes"
module_regex_enabled = "yes"  # GameMetadata.validate() usa RegEx.
module_svg_enabled = "yes"  # Ícones vetoriais.
module_webp_enabled = "yes"  # Texturas importadas sem perdas.
module_freetype_enabled = "yes"  # Renderização de fontes.
module_text_server_fb_enabled = "yes"  # Text server leve (sem HarfBuzz/ICU).
module_mbedtls_enabled = "yes"  # TLS: reservado para download futuro de pacotes de jogos via HTTPS.
