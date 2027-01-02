/* Part 2 of geomtst.c: the checks */
static double random2(double limit)
{
    return ((double) rand() / RAND_MAX * 2 - 1) *
           pow(10, (double) rand() / RAND_MAX * log10(limit));
}

static double px(PointDWFixed *p) { return p->PDF_x.DWF_int + p->PDF_x.DWF_frac / 65536.0; }
static double py(PointDWFixed *p) { return p->PDF_y.DWF_int + p->PDF_y.DWF_frac / 65536.0; }

static void randomPoint(PointDWFixed *p)
{
    p->PDF_x.DWF_int = rand() % 3000; p->PDF_x.DWF_frac = rand();
    p->PDF_y.DWF_int = rand() % 3000; p->PDF_y.DWF_frac = rand();
}

static void randomCurve(CadCurve *c)
{
    PointDWFixed a, b;

    randomPoint(&a);
    randomPoint(&b);
    if (rand() & 1) {
        CadCurveSetCircle(c, &a, 65536 + rand() % (1000 * 65536),
                          rand() % CAD_FULL_TURN, 1 + rand() % CAD_FULL_TURN);
    } else {
        CadCurveSetLine(c, &a, &b);
    }
}

/* Distance of a point from a curve without ends */
static double away(CadCurve *c, PointDWFixed *p)
{
    double x = px(p) - px(&c->CCV_point), y = py(p) - py(&c->CCV_point);

    if (c->CCV_isCircle) {
        return fabs(hypot(x, y) - c->CCV_radius / 65536.0);
    }
    return fabs(x * c->CCV_unit.CV_y - y * c->CCV_unit.CV_x) / CAD_UNIT_ONE;
}

/* Number of intersections by double precision, -1: too near to a limit */
static int count(CadCurve *a, CadCurve *b)
{
    double x = px(&b->CCV_point) - px(&a->CCV_point),
           y = py(&b->CCV_point) - py(&a->CCV_point), d,
           r = a->CCV_radius / 65536.0, s = b->CCV_radius / 65536.0;

    if (a->CCV_isCircle && b->CCV_isCircle) {
        d = hypot(x, y);
        if (fabs(d - r - s) < 0.1 || fabs(d - fabs(r - s)) < 0.1) return -1;
        return (d < r + s && d > fabs(r - s)) ? 2 : 0;
    }
    if (!a->CCV_isCircle && !b->CCV_isCircle) return 1;
    d = a->CCV_isCircle ? away(b, &a->CCV_point) : away(a, &b->CCV_point);
    if (fabs(d - r - s) < 0.1) return -1;
    return d < r + s ? 2 : 0;
}

static int curves(void)
{
    double angle = 0, mean = 0, cut = 0, back = 0, side = 0, e, x, y;
    long i, errors = 0, tests = 0;
    CadCurve a, b, c;
    CadVector v;
    PointDWFixed p[2], q;
    sdword m, n, pos;
    int k, want;

    for (i = 0; i < 400000; i++) {
        v.CV_x = (sdword) (random2(20000) * 65536);
        v.CV_y = (sdword) (random2(20000) * 65536);
        if (CadAbs(v.CV_x) > 65536 || CadAbs(v.CV_y) > 65536) {
            m = CadGeomGetAngle(&v);
            e = atan2(-(double) v.CV_y, v.CV_x) * 1800000 / M_PI;
            e = fabs(remainder(m - e, 3600000));
            angle = max(angle, e);
            if (m < 0 || m >= CAD_FULL_TURN) errors++;
        }
        m = rand() >> (rand() % 30);
        n = rand() >> (rand() % 30);
        e = fabs(CadGeomGetMean(m, n) - sqrt((double) m * n));
        mean = max(mean, e);

        randomCurve(&a);
        randomCurve(&b);
        want = count(&a, &b);
        k = CadCurveIntersect(&a, &b, p);
        if (want >= 0 && k != want &&
            fabs((double) CadGeomGetCross(&a.CCV_unit, &b.CCV_unit)) >
            CAD_UNIT_ONE / 4096.0) {
            if (errors++ < 5) printf("%d points, not %d\n", k, want);
        }
        if (want == 1 &&
            fabs((double) CadGeomGetCross(&a.CCV_unit, &b.CCV_unit)) <
            CAD_UNIT_ONE / 10.0) continue;      /* almost parallel */
        while (want > 0 && k-- > 0) {
            if (fabs(px(&p[k])) > 20000 || fabs(py(&p[k])) > 20000) continue;
            tests++;
            e = max(away(&a, &p[k]), away(&b, &p[k]));
            cut = max(cut, e);

            /* Point to position and back */
            pos = CadCurveGetPosition(&a, &p[k]);
            CadCurveGetPoint(&a, pos, &q);
            e = hypot(px(&q) - px(&p[k]), py(&q) - py(&p[k]));
            back = max(back, e);
            if (!CadCurveIsOn(&a, pos) &&
                CadCurveGetDistance(&a, &p[k]) < 8) errors++;
            if (pos > 0 && pos < a.CCV_length &&
                CadCurveGetDistance(&a, &p[k]) > 200) errors++;

            /* A cut curve has the same points */
            CadCurveCut(&a, pos, pos + 300000, &c);
            CadCurveGetPoint(&c, 0, &q);
            e = hypot(px(&q) - px(&p[k]), py(&q) - py(&p[k]));
            back = max(back, e);
        }

        /* The parallel curve through a point */
        randomPoint(&q);
        if (CadCurveMakeParallel(&a, CadCurveGetSide(&a, &q), &c)) {
            e = away(&c, &q);
            side = max(side, e);
        }
    }
    x = 65536;
    y = angle;
    printf("curves, %ld points, %ld errors. Largest errors in 1/65536 point: "
           "intersection %.1f, position %.1f, parallel %.1f; angle %.2f / "
           "10000 degree, root %.2f\n", tests, errors, cut * x, back * x,
           side * x, y, mean);
    return errors || angle > 1 || mean > 1.5 || cut * x > 100 ||
           back * x > 400 || side * x > 8;
}

/* Tangents from a point: on the circle, and with a right angle there */
static int tangents(void)
{
    double on = 0, right = 0;
    long i, bad = 0;

    for (i = 0; i < 200000; i++) {
        PointDWFixed from, p[2], c = {{0, 100}, {0, 200}};
        CadVector v, r, w;
        CadCurve circle;
        double d, a, radius = 1 + fabs(random2(900));
        int k;

        v.CV_x = (sdword) (random2(1500) * 65536);
        v.CV_y = (sdword) (random2(1500) * 65536);
        CadGeomAddVector(&c, &v, &from);
        CadCurveSetCircle(&circle, &c, (sdword) (radius * 65536), 0,
                          CAD_FULL_TURN);
        d = hypot(v.CV_x, v.CV_y) / 65536;
        k = CadCurveGetTangents(&circle, &from, p);
        if (fabs(d - radius) < 0.5) {
            continue;
        }
        if (k != (d > radius ? 2 : 0)) {
            bad++;
            continue;
        }
        while (k--) {
            CadGeomGetVector(&c, &p[k], &r);
            CadGeomGetVector(&p[k], &from, &w);
            on = max(on, fabs(hypot(r.CV_x, r.CV_y) - radius * 65536));
            a = ((double) r.CV_x * w.CV_x + (double) r.CV_y * w.CV_y) /
                hypot(r.CV_x, r.CV_y) / hypot(w.CV_x, w.CV_y);
            right = max(right, fabs(a) * radius * 65536);   /* on the circle */
        }
    }
    printf("tangents: %ld errors, largest distance in 1/65536 point: circle "
           "%.1f, along it %.1f\n", bad, on, right);
    return bad || on > 100 || right > 100;
}

int main(void)
{
    double length = 0, unit = 0, cross = 0, e;
    PointDWFixed a = {{0, 0}, {0, 0}}, b;
    CadVector v, w, u, t;
    sdword dist;
    long i;

    for (i = 0; i < 400000; i++) {
        double x = floor(random2(20000) * 65536), y = floor(random2(20000) * 65536);
        double l = sqrt(x * x + y * y), m, s;
        v.CV_x = (sdword) x;
        v.CV_y = (sdword) y;
        length = max(length, fabs(CadGeomGetUnit(&v, &u) - l));
        if (l > 65536) {
            e = hypot(u.CV_x / 1073741824.0 - x / l,
                      u.CV_y / 1073741824.0 - y / l);
            unit = max(unit, e * l);    /* error at the end of the vector */
        }
        /* Intersection with a line through b */
        w.CV_x = (sdword) (random2(1000) * 65536);
        w.CV_y = (sdword) (random2(1000) * 65536);
        CadGeomAddVector(&a, &w, &b);
        t.CV_x = (sdword) (random2(1000) * 65536);
        t.CV_y = (sdword) (random2(1000) * 65536);
        m = hypot(t.CV_x, t.CV_y);
        if (l < 65536 * 10. || m < 65536 * 10.) {
            continue;
        }
        s = (x * t.CV_y - y * t.CV_x) / l / m;
        CadGeomGetUnit(&t, &t);
        if (fabs(s) < 0.1 || !CadGeomIntersect(&a, &u, &b, &t, &dist)) {
            continue;
        }
        e = ((double) w.CV_x * t.CV_y - (double) w.CV_y * t.CV_x) /
            (x / l * t.CV_y - y / l * t.CV_x);
        CadGeomGoAlong(&a, &u, dist, &b);
        cross = max(cross, hypot(
            b.PDF_x.DWF_int * 65536.0 + b.PDF_x.DWF_frac - x / l * e,
            b.PDF_y.DWF_int * 65536.0 + b.PDF_y.DWF_frac - y / l * e));
    }
    printf("largest errors in 1/65536 point: length %.2f, unit %.2f, "
           "intersection %.2f\n", length, unit, cross);
    if (curves() | tangents()) {
        return 1;
    }
    return length > 2 || unit > 4 || cross > 40;
}
