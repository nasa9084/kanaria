// like Dev/App/ZenzBenchmark.swift: model threads
#include "kanaria_zenz.h"
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>
using namespace std;
static double kb(const char*k){ifstream f("/proc/self/status");string l;while(getline(f,l))if(l.rfind(k,0)==0)return atof(l.c_str()+string(k).size()+1)/1024;return 0;}
int main(int c,char**v){auto now=[]{return chrono::steady_clock::now();};auto ms=[](auto d){return chrono::duration<double,milli>(d).count();};
double a0=kb("RssAnon");auto t=now();auto*z=kanaria_zenz_create(v[1],6,atoi(v[2]));double load=ms(now()-t);double a1=kb("RssAnon");
struct Q{string p;vector<string>c;};
#define P(ctx,r) string(ctx[0]?u8"\uee02" ctx:"")+u8"\uee00" r u8"\uee01"
vector<Q> q={{P(u8"",u8"カイトウ"),{u8"回答",u8"解答",u8"解凍",u8"怪盗",u8"会頭",u8"解党"}},
{P(u8"冷凍した肉を",u8"カイトウスル"),{u8"解凍する",u8"回答する",u8"解答する",u8"怪盗する",u8"会頭する",u8"解党する"}},
{P(u8"あれからずいぶん",u8"ジカンガタッタ"),{u8"時間が経った",u8"時間がたった",u8"時間が立った",u8"時間が建った",u8"時間が断った",u8"時間が絶った"}},
{P(u8"",u8"キョウハイイテンキデスネ"),{u8"今日はいい天気ですね",u8"今日は良い天気ですね",u8"きょうはいい天気ですね",u8"今日はいい転機ですね",u8"今日は言い天気ですね",u8"今日はいいてんきですね"}},
{P(u8"明日の会議ですが、",u8"サンカシャハナンニンデスカ"),{u8"参加者は何人ですか",u8"参加者はなん人ですか",u8"参加者は何にんですか",u8"参加者は難任ですか",u8"傘下者は何人ですか",u8"参加者はなんにんですか"}},
{P(u8"新しいキーボードを使っています。",u8"ヘンカンノセイドガヨクナリマシタ"),{u8"変換の精度が良くなりました",u8"変換の精度がよくなりました",u8"変換の制度が良くなりました",u8"変換の制度がよくなりました",u8"返還の精度が良くなりました",u8"変換のせいどがよくなりました"}}};
vector<double> T;for(int r=0;r<=20;r++)for(auto&x:q){vector<const char*>cs;for(auto&s:x.c)cs.push_back(s.c_str());float s[6];t=now();if(!kanaria_zenz_scores(z,x.p.c_str(),cs.data(),6,s))return 1;if(r)T.push_back(ms(now()-t));}
sort(T.begin(),T.end());printf("%s th%s median %.1f p95 %.1f max %.1f load %.0f anon +%.1f/+%.1fMB rssfile %.0fMB\n",v[1],v[2],T[T.size()/2],T[(T.size()-1)*95/100],T.back(),load,a1-a0,kb("RssAnon")-a0,kb("RssFile"));}
