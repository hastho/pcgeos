/* dxfmain.c: DXF test, see dxf.sh.
 * AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude) */
static int errors;

static void check(int ok, const char *name, double a, double b)
{
    if (!ok && errors++ < 20) {
        printf("ERROR %s: %.9g, expected %.9g\n", name, a, b);
    }
}

static double randomIn(double limit)
{
    return (rand() / (double) RAND_MAX * 2 - 1) * limit;
}

static void testNumbers(void)
{
    static const struct { const char *text; word decimals; sdword value; }
    values[] = {
        { "12.5", 4, 125000 }, { " -0.00005", 4, -1 }, { "1.25E+01", 2, 1250 },
        { "1e20", 4, 0x7fffffff }, { "-1e20", 4, -0x7fffffff }, { "", 4, 0 },
        { "1e-20", 4, 0 }, { ".5", 0, 1 }, { "0.49999999999999999", 0, 0 },
        { "123456789012", 0, 0x7fffffff }, { "2147483647", 0, 0x7ffffffe },
        { "1e99999999", 0, 0x7fffffff }, { "abc", 2, 0 }, { "-", 2, 0 },
        { "0.000000000001e12", 0, 1 }, { "1.2.3", 2, 120 }
    };
    char text[40];
    unsigned i;
    double value;
    word decimals;
    sdword result;

    for (i = 0; i < sizeof(values) / sizeof(values[0]); i++) {
        result = DxfReadNumber(values[i].text, values[i].decimals);
        /* 9 digits are exact */
        check(fabs((double) result - values[i].value) <= 2e-9 * 2147483647. +
              (values[i].value > 99999999 ? 10 : 0), values[i].text, result,
              values[i].value);
    }
    for (i = 0; i < 200000; i++) {
        decimals = rand() % 7;
        value = randomIn(pow(10, rand() % (9 - decimals)));
        sprintf(text, (i & 1) ? "%.16g" : "%.12E", value);
        value *= pow(10, decimals);
        result = DxfReadNumber(text, decimals);
        check(fabs(result - value) <= 0.5001 + fabs(value) * 1e-8, text,
              result, value);
    }
}

static void testMatrix(void)
{
    DxfMatrix matrix;
    CadVector base;
    CadVector factor;
    CadVector position;
    CadVector point;
    CadVector result;
    double e[6];
    double f[6];
    double x;
    double y;
    double a;
    double limit;
    sdword angle;
    sdword scale;
    Boolean mirrored;
    Boolean same;
    int i;
    int depth;
    int used = 0;

    for (i = 0; i < 100000; i++) {
        DxfSetMatrix(&matrix);
        e[0] = e[3] = 1;
        e[1] = e[2] = e[4] = e[5] = 0;
        limit = 1;
        same = TRUE;
        for (depth = 0; depth < 2; depth++) {
            base.CV_x = (sdword) randomIn(100000);
            base.CV_y = (sdword) randomIn(100000);
            position.CV_x = (sdword) randomIn(1000000);
            position.CV_y = (sdword) randomIn(1000000);
            factor.CV_x = (sdword) randomIn(5000000);
            factor.CV_y = (sdword) randomIn(5000000);
            if (i % 2) {
                factor.CV_y = (i % 4 == 1) ? factor.CV_x : -factor.CV_x;
            } else {
                same = FALSE;
            }
            angle = (i % 3) ? (sdword) randomIn(7200000) :
                    (rand() % 8 - 4) * 900000;
            if (!DxfAddMatrix(&matrix, &base, &factor, angle, &position)) {
                break;
            }
            a = angle * M_PI / 1800000;
            f[0] = cos(a) * factor.CV_x / 1e6;
            f[1] = -sin(a) * factor.CV_y / 1e6;
            f[2] = sin(a) * factor.CV_x / 1e6;
            f[3] = cos(a) * factor.CV_y / 1e6;
            f[4] = position.CV_x - f[0] * base.CV_x - f[1] * base.CV_y;
            f[5] = position.CV_y - f[2] * base.CV_x - f[3] * base.CV_y;
            x = e[0] * f[4] + e[1] * f[5] + e[4];
            y = e[2] * f[4] + e[3] * f[5] + e[5];
            a = e[0] * f[0] + e[1] * f[2];
            e[1] = e[0] * f[1] + e[1] * f[3];
            e[0] = a;
            a = e[2] * f[0] + e[3] * f[2];
            e[3] = e[2] * f[1] + e[3] * f[3];
            e[2] = a;
            e[4] = x;
            e[5] = y;
        }
        if (depth < 2) {
            continue;
        }
        point.CV_x = (sdword) randomIn(1000000);
        point.CV_y = (sdword) randomIn(1000000);
        if (!DxfMovePoint(&matrix, &point, &result)) {
            continue;
        }
        used++;
        x = e[0] * point.CV_x + e[1] * point.CV_y + e[4];
        y = e[2] * point.CV_x + e[3] * point.CV_y + e[5];
        limit = 30;             /* of 2^20 parts, twice, with factor 5 */
        check(fabs(result.CV_x - x) < limit, "matrix x", result.CV_x, x);
        check(fabs(result.CV_y - y) < limit, "matrix y", result.CV_y, y);
        scale = DxfGetScale(&matrix, &angle, &mirrored);
        if (same && fabs(e[0]) + fabs(e[2]) > 0.05) {
            x = hypot(e[0], e[2]);
            check(fabs(scale / 1048576. - x) < 1e-4, "scale",
                  scale / 1048576., x);
            a = atan2(e[2], e[0]) * 180 / M_PI;
            x = fabs(angle / 10000. - a);
            x = fmod(x, 360);
            check(fabs(x) < 0.02 || fabs(x - 360) < 0.02, "angle",
                  angle / 10000., a);
            check(mirrored == (e[0] * e[3] - e[1] * e[2] < 0), "mirror",
                  mirrored, 0);
        }
    }
    check(used > 30000, "tested matrices", used, 30000);

    /* Broken files: no overflow */
    for (i = 0; i < 100000; i++) {
        DxfSetMatrix(&matrix);
        for (depth = 0; depth < 8; depth++) {
            base.CV_x = (sdword) randomIn(2147483647.);
            base.CV_y = (sdword) randomIn(2147483647.);
            factor.CV_x = (sdword) randomIn(2147483647.);
            factor.CV_y = (sdword) randomIn(2147483647.);
            position = base;
            if (!DxfAddMatrix(&matrix, &base, &factor, base.CV_x, &position)) {
                break;
            }
            DxfMovePoint(&matrix, &base, &result);
            DxfGetScale(&matrix, &angle, &mirrored);
        }
    }
}

static void testBulge(void)
{
    CadVector a = { 0, 0 };
    CadVector b = { 20000, 0 };
    CadVector m;

    /* A half circle counterclockwise from the left to the right is below */
    DxfGetBulge(&a, &b, DXF_FACTOR_ONE, &m);
    check(m.CV_x == 10000 && m.CV_y == -10000, "bulge", m.CV_y, -10000);
    DxfGetBulge(&b, &a, DXF_FACTOR_ONE, &m);
    check(m.CV_x == 10000 && m.CV_y == 10000, "bulge", m.CV_y, 10000);
}

static void testText(void)
{
    static const struct { const char *in; int utf8; int multi;
                          const char *out; }
    texts[] = {
        { "%%c20 %%p0.1 45%%d", 0, 0, "\xd8" "20 \xb1" "0.1 45\xb0" },
        { "%%uTitle%%u 100%%%", 0, 0, "Title 100%" },
        { "%%065%%", 0, 0, "A" }, { "%", 0, 0, "%" }, { "50%%%%x", 0, 0, "50%%x" },
        { "\\U+00B0 \\U+2205 \\U+4E00 \\U+12", 0, 0, "\xb0 \xd8 _ 12" },
        { "{\\fArial|b0;A\\PB}\\H2.5x;C\\~D\\\\E\\{", 0, 1, "A\rBC D\\E{" },
        { "\\Lunder\\l \\Hx", 0, 1, "under " }, { "a\\", 0, 1, "a\\" },
        { "\xc3\xa4\xc2\xb0\xe2\x82\xac!", 1, 0, "\xe4\xb0_!" },
        { "\xc3", 1, 0, NULL }, { "a\tb", 0, 0, "a b" }
    };
    char text[64];
    unsigned i;
    int j;
    int length;

    for (i = 0; i < sizeof(texts) / sizeof(texts[0]); i++) {
        strcpy(text, texts[i].in);
        DxfFixText(text, texts[i].utf8, texts[i].multi);
        if (texts[i].out && strcmp(text, texts[i].out)) {
            errors++;
            printf("ERROR text %u: %s\n", i, text);
        }
    }
    for (i = 0; i < 300000; i++) {
        char *p;
        length = rand() % 12;
        p = malloc(length + 1);     /* the sanitizer finds each overrun */
        for (j = 0; j < length; j++) {
            p[j] = (rand() % 3) ? "\\%{}U+;HPpSd\xc3\xa4\xe2"[rand() % 15] :
                   (char) (rand() % 255 + 1);
        }
        p[length] = 0;
        DxfFixText(p, i & 1, i & 2);
        DxfReadNumber(p, 4);
        DxfFindLineStyle(p);
        DxfGetHash(p);
        free(p);
    }
}

static void testNames(void)
{
    check(DxfFindLineStyle("CENTER2") == LS_DASHDOT, "center", 0, 0);
    check(DxfFindLineStyle("Hidden") == LS_DASHED, "hidden", 0, 0);
    check(DxfFindLineStyle("ACAD_ISO07W100") == LS_DOTTED, "iso dot", 0, 0);
    check(DxfFindLineStyle("DASHDOTX2") == LS_DASHDOT, "dashdot", 0, 0);
    check(DxfFindLineStyle("DASHED") == LS_DASHED, "dashed", 0, 0);
    check(DxfFindLineStyle("DOT") == LS_DOTTED, "dot", 0, 0);
    check(DxfFindLineStyle("CONTINUOUS") == LS_SOLID, "solid", 0, 0);
    check(DxfGetHash("Wall") == DxfGetHash("WALL"), "hash", 0, 0);
    check(DxfGetHash("WALL1") != DxfGetHash("WALL2"), "hash 2", 0, 0);
}

static void testColors(void)
{
    byte rgb[3];
    int i;

    for (i = 1; i < 256; i++) {
        DxfGetColor(i, rgb);
        /* An equal color can have a lower number */
        check(DxfFindColor(rgb[0], rgb[1], rgb[2]) <= i, "color", i, i);
    }
    check(DxfFindColor(0, 0, 0) == 7, "black", 0, 7);
    check(DxfFindColor(255, 0, 0) == 1, "red", 0, 1);
    check(DxfFindColor(0, 0, 255) == 5, "blue", 0, 5);
}

int main(void)
{
    testNumbers();
    testMatrix();
    testBulge();
    testText();
    testNames();
    testColors();
    printf("dxf: %d errors\n", errors);
    return errors != 0;
}
