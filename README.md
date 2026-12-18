# Regresión Beta y Depreciación de Autos Usados en Argentina

Trabajo final para **Enfoque Estadístico del Aprendizaje (EEA)** — Maestría en Ciencia de Datos (UBA).

## Presentación interactiva (GitHub Pages)

- **Ver presentación en vivo:** https://agustinberna.github.io/EEA_autosusados/
- **Atajos útiles durante la exposición:**
  - `←` / `→` o barra espaciadora: avanzar o retroceder diapositiva
  - `N`: abrir notas del expositor
  - `E`: activar modo edición (permite editar textos y reemplazar gráficos y luego descargar copia con **Guardar copia**)
  - `F`: pantalla completa

## Contenido del repositorio

| Archivo | Descripción |
|---|---|
| `index.html` | Presentación de **28 diapositivas principales + 6 de Anexo técnico** (10 gráficos embebidos, densidad beta interactiva con referencia, simulación de 20.000 dólares y calculadora en vivo con volumen de publicaciones) |
| `analisis_regresion_beta.R` | Script reproducible en R usando `betareg`, `lmtest` y `emmeans` |
| `Beta_Regression_perdida_valor.ipynb` | Notebook ejecutada en Python con explicaciones paso a paso, gráficos, pruebas LRT y calculadora |
| `data/dataset_imputado.parquet` | Conjunto de datos imputado sobre publicaciones de MercadoLibre Argentina |
| `eda/01_eda_limpieza.ipynb` | Notebook en Python: cálculo del target, limpieza y análisis exploratorio sobre el dataset final |
| `data/dataset_modelo.parquet` | **Dataset limpio y listo para modelar** (salida del notebook anterior) |
| `data/referencias/` | Precios 0km corregidos (guías CCA), tipo de cambio mensual, CPI e IPA |
| `eda/recalcular_0km.py` | Script que regenera `data/referencias/0km_corregido.parquet` (no hace falta correrlo) |

## Resumen del modelo final

- **Cohorte analítica:** `60.243` vehículos usados (años 2011 a 2025, `≥ 5.000` kilómetros, `256` modelos con `≥ 20` avisos, tras limpiar `1.847` precios de salida anómalos).
- **Variable respuesta:** pérdida de valor respecto del precio de salida oficial deflactado por índice sectorial propio $I_t$ (base 2025–2026 = 1,00).
- **Especificación en R (`betareg`):** submodelo de media con enlace `logit` e interacciones (`marca × antigüedad` y `kilometraje × antigüedad`) + submodelo de precisión $\phi$ con enlace `log` incorporando **`log(volumen)`** (volumen de publicaciones por modelo, calculado exclusivamente sobre entrenamiento).
- **Desempeño en prueba (`12.049` autos):** error absoluto medio `6,53` puntos (similar a regresión lineal: `6,56`), correlación al cuadrado `0,737`, **`+807,5` de log-verosimilitud** frente a la regresión lineal y residuos cuantílicos centrados (`media = +0,003`, `desvío = 0,954`).

## Dataset para el modelo (`data/dataset_modelo.parquet`)

`62.567` autos × 13 columnas, sin nulos. Sale de `eda/01_eda_limpieza.ipynb`.

- **Target:** `depreciacion = 1 - precio_usd / precio_0km`, en (0, 1).
- **Precio 0km:** guías CCA en dólar blue del año del auto, llevado a USD 2026 por CPI de EE.UU. Para autos de 2020 a 2024 (cepo y brecha) se usa el precio 0km actual del mismo modelo.
- **Variables:** `antiguedad` (1 a 15), `kilometros`, `marca`, `modelo`, `tipo_vehiculo`, `cilindrada_l`, `potencia_hp`, `combustible`, `transmision`, `puertas`. Además `precio_usd` y `precio_0km`, que **no** deben usarse como predictoras porque forman el target.
- **Limpieza:** duplicados, datos imposibles (puertas, potencia, km de relleno, más de 60.000 km por año), precios fuera de rango respecto de su marca, modelo y año, y outliers de depreciación (3×IQR por antigüedad).

Para correr el notebook (desde `eda/`): `pip install -r requirements.txt` y ejecutarlo de arriba a abajo.

## Cómo reproducir en R

```r
install.packages(c("arrow", "dplyr", "betareg", "lmtest", "emmeans", "ggplot2"))
source("analisis_regresion_beta.R")
```

