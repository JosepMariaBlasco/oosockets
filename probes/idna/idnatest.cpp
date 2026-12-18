// Runs Unicode's own tests on src/idna.h: IdnaTestV2.txt (UTS #46) and
// NormalizationTest.txt (NFC). See README.md.
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include "../../src/idna.h"

static std::vector<std::string> split(const std::string &l, char by)
{
    std::vector<std::string> v(1);
    for (char c : l)
    {
        if (c == by) v.push_back(""); else v.back() += c;
    }
    for (std::string &s : v)
    {
        size_t a = s.find_first_not_of(" \t"), b = s.find_last_not_of(" \t");
        s = a == std::string::npos ? "" : s.substr(a, b - a + 1);
    }
    return v;
}

// \uXXXX and \x{XXXX}; false: a surrogate alone, which UTF-8 cannot have.
static bool unescape(const std::string &s, std::string &out)
{
    out.clear();
    if (s == "\"\"") return true;
    for (size_t i = 0; i < s.size(); i++)
    {
        if (s[i] != '\\') { out += s[i]; continue; }
        uint32_t c;
        if (s[i + 1] == 'u') { c = (uint32_t)strtoul(s.substr(i + 2, 4).c_str(), nullptr, 16); i += 5; }
        else { size_t e = s.find('}', i); c = (uint32_t)strtoul(s.substr(i + 3, e - i - 3).c_str(), nullptr, 16); i = e; }
        if (c >= 0xD800 && c <= 0xDFFF) return false;
        out += idnaEncode(IdnaText(1, c));
    }
    return true;
}

// The codes we look at: not the hyphens' (V2 and V3), nor X4_2, which says in
// toUnicode what A4_2 says in toASCII, an empty label.
static std::string codes(const std::string &s)
{
    std::string r;
    for (const std::string &c : split(s.size() > 2 ? s.substr(1, s.size() - 2) : "", ','))
    {
        if (c != "" && c != "V2" && c != "V3" && c != "X4_2") r += c + " ";
    }
    return r;
}

int main(int argc, char **argv)
{
    if (argc < 3) return 2;
    int n = 0, skipped = 0, failed = 0;
    std::ifstream f(argv[1]);
    for (std::string l; std::getline(f, l); )
    {
        l = l.substr(0, l.find('#'));
        std::vector<std::string> v = split(l, ';');
        if (v.size() < 7) continue;
        std::string src, uni, asc;
        if (!unescape(v[0], src) || !unescape(v[1] == "" ? v[0] : v[1], uni)) { skipped++; continue; }
        if (v[3] == "") asc = uni; else unescape(v[3], asc);
        std::string us = v[2], as = v[4] == "" ? us : v[4];
        n++;
        std::vector<IdnaText> labels;
        std::string gotU, gotA;
        int eu = idnaProcess(src, labels);
        for (size_t i = 0; i < labels.size(); i++) gotU += (i ? "." : "") + idnaEncode(labels[i]);
        int ea = idnaConvert(src, gotA);
        // The root's dot is an empty label to the tests (A4_2), and good to us.
        bool root = !gotA.empty() && gotA.back() == '.' && codes(as) == "A4_2 " && ea == 0;
        bool wantA = codes(as) != "" && !root, wantU = codes(us) != "";
        bool ok = (eu != 0) == wantU && (ea != 0) == wantA;
        if (ok && !wantU) ok = gotU == uni;
        if (ok && !wantA) ok = gotA == asc;
        if (!ok)
        {
            failed++;
            if (failed <= 25) std::cout << "FAILED " << l << "\n   unicode " << gotU << " " << eu << "  ascii " << gotA << " " << ea << "\n";
        }
    }
    std::cout << "IdnaTestV2: " << n << " names, " << failed << " failed, " << skipped << " skipped (not UTF-8)\n";
    int nn = 0, nf = 0;
    std::ifstream g(argv[2]);
    for (std::string l; std::getline(g, l); )
    {
        l = l.substr(0, l.find('#'));
        std::vector<std::string> v = split(l, ';');
        if (v.size() < 5) continue;
        IdnaText c[5];
        for (int i = 0; i < 5; i++)
            for (const std::string &x : split(v[i], ' ')) c[i].push_back((uint32_t)strtoul(x.c_str(), nullptr, 16));
        nn++;
        bool ok = idnaNFC(c[0]) == c[1] && idnaNFC(c[1]) == c[1] && idnaNFC(c[2]) == c[1] && idnaNFC(c[3]) == c[3] && idnaNFC(c[4]) == c[3];
        if (!ok && ++nf <= 5) std::cout << "NFC FAILED " << l << "\n";
    }
    std::cout << "NormalizationTest: " << nn << " lines, " << nf << " failed\n";
    for (int i = 3; i < argc; i++)
    {
        std::string a; int e = idnaToAscii(argv[i], a);
        std::cout << argv[i] << " -> " << a << " " << idnaErrorText(e) << " -> " << idnaToUnicode(a) << "\n";
    }
    return failed + nf ? 1 : 0;
}
