using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Web.Script.Serialization;

namespace AideWin
{
    /// JSON 읽고 쓰기 (.NET Framework 기본 JavaScriptSerializer — 따로 DLL 없음)
    static class Json
    {
        static readonly JavaScriptSerializer S = new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 200 };
        public static Dictionary<string, object> ParseObject(string s) => (Dictionary<string, object>)S.DeserializeObject(s);
        public static string Write(object o) => S.Serialize(o);
    }

    /// 도구 인자 꺼내기
    static class Args
    {
        public static object Get(this Dictionary<string, object> d, string k) => d != null && d.TryGetValue(k, out var v) ? v : null;
        public static string Str(this Dictionary<string, object> d, string k)
        {
            var v = d.Get(k);
            if (v == null) return null;
            return v is string s ? s : Convert.ToString(v, CultureInfo.InvariantCulture);
        }
        public static Dictionary<string, object> Obj(this Dictionary<string, object> d, string k) =>
            d.Get(k) as Dictionary<string, object> ?? new Dictionary<string, object>();
        public static bool Has(this Dictionary<string, object> d, string k) => d.Get(k) != null;
        public static long Long(this Dictionary<string, object> d, string k, long def = 0)
        {
            var v = d.Get(k);
            if (v == null) return def;
            try { return Convert.ToInt64(v, CultureInfo.InvariantCulture); } catch { return def; }
        }
        public static int Int(this Dictionary<string, object> d, string k, int def = 0) => (int)d.Long(k, def);
        public static double Num(this Dictionary<string, object> d, string k, double def = double.NaN)
        {
            var v = d.Get(k);
            if (v == null) return def;
            try { return Convert.ToDouble(v, CultureInfo.InvariantCulture); } catch { return def; }
        }
        public static bool Bool(this Dictionary<string, object> d, string k, bool def = false)
        {
            var v = d.Get(k);
            if (v is bool b) return b;
            if (v is string s) return s == "true" || s == "1";
            return def;
        }
        public static List<object> List(this Dictionary<string, object> d, string k)
        {
            var v = d.Get(k);
            var list = new List<object>();
            if (v is IEnumerable e && !(v is string)) foreach (var x in e) list.Add(x);
            return list;
        }
    }
}
