"""Recalcula el precio 0km corrigiendo los errores de la fuente (ScrapperMELI, notebook 1.1).

Correcciones respecto de la fuente:
  1. Tipo de cambio del MES de la guía (la fuente usa el promedio del año).
     2019 sale del IPA de enero a mayo, así que usa el tipo de cambio de enero a mayo.
  2. Año pegado al precio en guías hasta 2016 ("2015 191" leído como 2.015.191): se descarta la fila.
  3. Moneda mal asignada en guías hasta 2016: se compara con el precio del mismo modelo (o de la
     marca, si lista mayormente en USD) en las guías 2021+, donde pesos y dólares no se confunden. No se usa el precio del usado.

Reutiliza el matching de ScrapperMELI. Salida: data/referencias/0km_corregido.parquet
No hace falta correrlo: su salida ya está en data/referencias/0km_corregido.parquet.
Para regenerarla hace falta el repo ScrapperMELI (módulo mlcars). Uso, desde la raíz del repo:
    SCRAPPER_MELI=/ruta/a/ScrapperMELI python eda/recalcular_0km.py
"""
import os
import sys
from pathlib import Path

import numpy as np
import pandas as pd

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.environ.get("SCRAPPER_MELI", "../ScrapperMELI"), "Prod/code"))
from mlcars import precio_0km as p0

REF = Path("data/referencias")
BASE = 2026

tc = pd.read_csv(REF / "tc_mensual.csv")
cpi = pd.read_csv(REF / "cpi_anual.csv").set_index("anio")["cpi"]
ipa = pd.read_csv(REF / "ipa_anual.csv").set_index("anio")["ipa"]

g = p0.asignar_moneda(pd.read_parquet(REF / "cca_raw.parquet")).rename(columns={"anio_guia": "anio", "mes_guia": "mes"})
g["modelo"] = g["modelo"].fillna("")
g = g[g["anio"] >= 2011].merge(tc, on=["anio", "mes"], how="left")      # el análisis usa autos 2011+
g["infl"] = cpi[BASE] / g["anio"].map(cpi)

# 2. año pegado al precio
pegado = (g["anio"] <= 2016) & (g["p0"] >= 2_000_000) & g["p0"].astype("int64").astype(str).str.match(r"20[01]\d")
print("Filas con el año pegado al precio:", pegado.sum())
g = g[~pegado].copy()

# 3. moneda
g["si_ars"] = g["p0"] / g["oficial"] * g["infl"]
g["si_usd"] = g["p0"] * g["infl"]
g["usd"] = np.where(g["moneda"] == "ARS", g["si_ars"], g["si_usd"])
g["clave"] = np.where(g["modelo"] != "", g["modelo"], g["version"])
ok = g[(g["anio"] >= 2021) & g["usd"].between(8_000, 1_000_000)]
ancla = pd.Series(pd.MultiIndex.from_frame(g[["marca", "clave"]]).map(ok.groupby(["marca", "clave"])["usd"].median()), index=g.index)
m21 = ok.groupby("marca").agg(usd=("usd", "median"), en_usd=("moneda", lambda m: (m == "USD").mean()))
ancla = ancla.fillna(g["marca"].map(m21.loc[m21["en_usd"] >= 0.75, "usd"]))   # por marca solo si lista mayormente en USD
d_ars, d_usd = np.log(g["si_ars"] / ancla).abs(), np.log(g["si_usd"] / ancla).abs()
nueva = pd.Series(np.where(d_ars <= d_usd, "ARS", "USD"), index=g.index)
cambia = (g["anio"] <= 2016) & ancla.notna() & (nueva != g["moneda"])
print("Filas con moneda corregida:", cambia.sum(), "de", (g["anio"] <= 2016).sum())
print(g[cambia].groupby(["marca", "moneda"]).size().sort_values(ascending=False).head(15))
g["moneda_fuente"] = g["moneda"]
g.loc[cambia, "moneda"] = nueva[cambia]

# 1. a USD de BASE
es_ars = g["moneda"] == "ARS"
for c in ["oficial", "blue"]:
    g["usd_" + c] = np.where(es_ars, g["p0"] / g[c], g["p0"]) * g["infl"]
partes = [g.assign(fuente="guia")]
for y in [2017, 2018, 2019]:                                             # sin guía: guía 2016 x IPA
    b = g[g["anio"] == 2016].copy()
    t = tc[(tc["anio"] == y) & ((y != 2019) | (tc["mes"] <= 5))][["oficial", "blue"]].mean()
    for c in ["oficial", "blue"]:
        b["usd_" + c] = np.where(b["moneda"] == "ARS", b["p0"] * ipa[y] / ipa[2016] / t[c], b["p0"]) * cpi[BASE] / cpi[y]
    partes.append(b.assign(anio=y, fuente="ipa"))
ref = pd.concat(partes, ignore_index=True)
ref["en_usd"] = (ref["moneda"] == "USD").astype(float)
ref = ref[ref["usd_oficial"].between(8_000, 1_000_000)]                  # errores de lectura
ref = ref.groupby(["anio", "marca", "modelo", "version", "fuente"], as_index=False)[["usd_oficial", "usd_blue", "en_usd"]].mean()
ref["clave_modelo"] = np.where(ref["modelo"] != "", ref["modelo"], ref["version"])
ref["clave_modelo"] = ref["clave_modelo"].map(p0._limpiar)
ref["version_l"] = ref["version"].map(p0._limpiar)

# matching: 0km del año del auto y 0km actual (guías 2025-2026) del mismo modelo
d = pd.read_parquet("data/dataset_imputado.parquet", columns=["marca", "modelo", "version", "anio"])
d = d[d["anio"].between(2011, 2025)].drop_duplicates()
m = p0.matchear(d, ref).rename(columns={"precio_0km_usd_oficial": "p0_oficial", "precio_0km_usd_blue": "p0_blue", "precio_0km_match": "match"})
h = p0.matchear(d[["marca", "modelo", "version"]].drop_duplicates().assign(anio=BASE), ref[ref["anio"] >= 2025], max_dist=1)
h = h.rename(columns={"precio_0km_usd_blue": "p0_actual", "precio_0km_match": "match_actual"})
m = m.merge(h[["marca", "modelo", "version", "p0_actual", "match_actual"]], on=["marca", "modelo", "version"], how="left")
# ¿el 0km del año está listado en dólares? (versión matcheada; si no, lo que domina en la marca ese año)
ver = ref.groupby(["anio", "marca", "version_l"])["en_usd"].mean()
mar = ref.groupby(["anio", "marca"])["en_usd"].mean()
mk = m["marca"].map(p0.norm_marca)
lista = pd.Series(pd.MultiIndex.from_arrays([m["anio_ref"], mk, m["version_guia"]]).map(ver), index=m.index)
lista = lista.fillna(pd.Series(pd.MultiIndex.from_arrays([m["anio_ref"], mk]).map(mar), index=m.index))
m["lista_en_usd"] = (lista > 0.5).where(lista.notna())
m.to_parquet(REF / "0km_corregido.parquet", index=False)
print(m.shape, m["match"].value_counts(normalize=True).round(3).to_dict())
