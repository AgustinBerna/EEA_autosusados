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
| `index.html` | Presentación de **27 diapositivas principales + 6 de Anexo técnico** (10 gráficos embebidos, densidad beta interactiva con referencia, simulación de 20.000 dólares y calculadora en vivo con volumen de publicaciones) |
| `analisis_regresion_beta.R` | Script reproducible en R usando `betareg`, `lmtest` y `emmeans` |
| `Beta_Regression_perdida_valor.ipynb` | Notebook ejecutada en Python con explicaciones paso a paso, gráficos, pruebas LRT y calculadora |
| `data/dataset_imputado.parquet` | Conjunto de datos imputado sobre publicaciones de MercadoLibre Argentina |

## Resumen del modelo final

- **Cohorte analítica:** `60.243` vehículos usados (años 2011 a 2025, `≥ 5.000` kilómetros, `256` modelos con `≥ 20` avisos, tras limpiar `1.847` precios de salida anómalos).
- **Variable respuesta:** pérdida de valor respecto del precio de salida oficial deflactado por índice sectorial propio $I_t$ (base 2025–2026 = 1,00).
- **Especificación en R (`betareg`):** submodelo de media con enlace `logit` e interacciones (`marca × antigüedad` y `kilometraje × antigüedad`) + submodelo de precisión $\phi$ con enlace `log` incorporando **`log(volumen)`** (volumen de publicaciones por modelo, calculado exclusivamente sobre entrenamiento).
- **Desempeño en prueba (`12.049` autos):** error absoluto medio `6,53` puntos (similar a regresión lineal: `6,56`), correlación al cuadrado `0,737`, **`+807,5` de log-verosimilitud** frente a la regresión lineal y residuos cuantílicos centrados (`media = +0,003`, `desvío = 0,954`).

## Cómo reproducir en R

```r
install.packages(c("arrow", "dplyr", "betareg", "lmtest", "emmeans", "ggplot2"))
source("analisis_regresion_beta.R")
```

## Cómo trabajar colaborativamente

1. Cloná el repositorio:
   ```bash
   git clone https://github.com/AgustinBerna/EEA_autosusados.git
   ```
2. Para proponer cambios en la presentación, editá `index.html` (o usá el botón **Editar** → **Guardar copia** y reemplazá `index.html`), hacé commit en una rama o en `main` y subilo con `git push`.
3. Cada push a `main` actualiza automáticamente la web en https://agustinberna.github.io/EEA_autosusados/ (requiere tener GitHub Pages habilitado en **Settings → Pages → Branch: `main` / `(root)`**).
