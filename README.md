# Regresión beta aplicada a la depreciación de autos usados en Argentina

Trabajo final de **Enfoque Estadístico del Aprendizaje** · Maestría en Ciencia de Datos · Universidad de Buenos Aires · 2026

Axel Allo · Agustín Bernacchia · Pablo García Parisi · Tomás Roel

**[Ver la presentación interactiva](https://agustinberna.github.io/EEA_autosusados/)** · [Explorar los datos](eda/01_eda_limpieza.ipynb) · [Ver el modelado y las aplicaciones](02_modelado_beta.ipynb)

¿Qué proporción de su valor pierde un auto usado respecto de su precio de referencia como 0 km? ¿Cuánto varía esa pérdida entre autos de características similares? Usamos publicaciones de Mercado Libre Argentina para estudiar ambas preguntas con una regresión beta.

## Cómo medimos la depreciación

```text
depreciación = 1 − precio publicado del usado / precio de referencia del 0 km
```

Por ejemplo, si el usado se publica a USD 15.000 y la referencia es USD 20.000, la depreciación estimada es del **25 %**.

El precio de referencia se construye a partir de las guías de la Cámara del Comercio Automotor (CCA). Para 2020–2024 se usa el precio actual del 0 km del mismo modelo. Para los demás años se convierte el precio histórico a dólares al tipo de cambio blue y se ajusta por la inflación de Estados Unidos. Este cambio de criterio puede afectar la comparación entre antigüedades.

El análisis se limita a depreciaciones estrictamente entre 0 y 1. Los dos precios se usan para construir la respuesta y se excluyen de los predictores. Los avisos reflejan precios publicados. El estudio compara vehículos distintos y no sigue las ventas de un mismo auto a lo largo del tiempo.

## Del análisis exploratorio al modelo

1. **Preparación.** El [notebook de limpieza](eda/01_eda_limpieza.ipynb) cruza las publicaciones con los precios de referencia, calcula la depreciación y aplica controles de calidad. El resultado tiene 62.567 filas y 13 columnas.
2. **Partición.** El [notebook de modelado](02_modelado_beta.ipynb) elimina 108 filas idénticas y divide las **62.459 publicaciones** restantes en 49.967 para entrenamiento y 12.492 para prueba, con partición aleatoria 80/20 y semilla 42.
3. **Estimación.** Se comparan regresiones lineales por mínimos cuadrados ordinarios (OLS) y regresiones beta de complejidad creciente. El modelo final, **M5**, estima la media y la precisión de la distribución beta.
4. **Aplicación.** Se comparan perfiles de vehículos, se estima cuánto valor conservarían desde 0 km y se simula la pérdida durante la tenencia de un usado.

### ¿Qué estima M5?

| Componente | Enlace | Variables |
|---|---|---|
| Depreciación media (μ) | Logit | Antigüedad, logaritmo de la antigüedad, del kilometraje y de la potencia, cilindrada, marca agrupada, tipo de vehículo, combustible, transmisión y puertas |
| Precisión (φ) | Logarítmico | Antigüedad, logaritmo de la potencia y tipo de vehículo |

La media incluye dos interacciones que permiten que la asociación de la marca y del logaritmo del kilometraje con la depreciación cambie según la antigüedad. A igual media, una mayor precisión implica menor dispersión entre publicaciones comparables.

## Resultados en las 12.492 publicaciones de prueba

| Modelo | Error absoluto medio (puntos porcentuales) | Predicciones fuera del rango |
|---|---:|---:|
| OLS simple | 9,09 | 0 |
| Beta con precisión variable (M4) | 7,46 | 0 |
| **Beta con interacciones (M5)** | **7,12** | **0** |
| OLS con los mismos predictores que la media de M5 | 7,17 | 3 |

La diferencia de error entre M5 y OLS completo es pequeña. El aporte de la regresión beta es que permite estimar la dispersión y construir intervalos predictivos dentro de la escala de la depreciación. El intervalo del 80 % de M5 cubrió el **83,31 %** de los valores observados y el del 95 % cubrió el **95,14 %**. La cobertura varía con la antigüedad.

Son resultados de **validación interna**. Un mismo modelo comercial puede aparecer en ambos conjuntos y la muestra de prueba se usó para comparar especificaciones. Las diferencias ajustadas entre marcas se interpretan como asociaciones.

> Algunas tablas del anexo de la presentación corresponden a un análisis con deflactor sectorial y 60.243 publicaciones. El MAE de 6,53 puntos de esas tablas pertenece a esa especificación. Los resultados de este README corresponden al notebook de modelado de este repositorio.

## Cómo reproducir el análisis

Desde la raíz del repositorio, en un entorno de Python, instalá las dependencias e iniciá Jupyter.

```bash
python -m pip install -r eda/requirements.txt
python -m pip install scipy scikit-learn statsmodels patsy threadpoolctl
jupyter notebook
```

- **Para empezar por el modelo**, abrí [02_modelado_beta.ipynb](02_modelado_beta.ipynb) y ejecutá las celdas en orden. El archivo [dataset_modelo.parquet](data/dataset_modelo.parquet) ya está incluido.
- **Para reconstruir los datos**, ejecutá primero [01_eda_limpieza.ipynb](eda/01_eda_limpieza.ipynb) desde la carpeta `eda/`. Lee [dataset_imputado.parquet](data/dataset_imputado.parquet) y las [referencias de precios](data/referencias/), y vuelve a generar `data/dataset_modelo.parquet`. El script [recalcular_0km.py](eda/recalcular_0km.py) permite regenerar la referencia de 0 km.
- **Para exportar la calculadora**, la última celda de la sección 8.14 genera `exportacion_M5_bloque4.json`. En Jupyter local, omití `from google.colab import files` y `files.download(...)`. El archivo queda guardado en el directorio de trabajo.

La [presentación](index.html) también se puede abrir directamente en el navegador. Usá las flechas para recorrerla, `F` para pantalla completa y `N` para las notas del expositor.
