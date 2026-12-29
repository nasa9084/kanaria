#include "kanaria_zenz.h"
#include <cstdio>
int main(int c,char**v){auto*z=kanaria_zenz_create(v[1],6,2);
struct Q{const char*p;const char*c[6];};
Q q[]={{u8"\uee00カイトウ\uee01",{"回答","解答","解凍","怪盗","会頭","解党"}},{u8"\uee02冷凍した肉を\uee00カイトウスル\uee01",{"解凍する","回答する","解答する","怪盗する","会頭する","解党する"}},{u8"\uee02新しいキーボードを使っています。\uee00ヘンカンノセイドガヨクナリマシタ\uee01",{"変換の精度が良くなりました","変換の精度がよくなりました","変換の制度が良くなりました","変換の制度がよくなりました","返還の精度が良くなりました","変換のせいどがよくなりました"}}};
for(auto&x:q){float s[6];kanaria_zenz_scores(z,x.p,x.c,6,s);for(float f:s)printf("%.3f ",f);puts("");}}
