# ==============================================================================
# Regresión beta con precisión variable, volumen de publicaciones e interacciones
# Materia: Enfoque Estadístico del Aprendizaje (EEA)
# Librería principal: betareg (Cribari-Neto y Zeileis, 2010)
# ==============================================================================

# Si todavía no tenés instalado betareg, corré esta línea una sola vez:
# install.packages("betareg")

library(arrow)    # Lectura de archivos parquet
library(dplyr)    # Manipulación de tablas
library(betareg)  # Regresión beta clásica y con precisión variable
library(lmtest)   # Prueba de razón de verosimilitud (lrtest)
library(emmeans)  # Pruebas conjuntas por factor y medias marginales estimadas
library(ggplot2)  # Gráficos

set.seed(42)

# ------------------------------------------------------------------------------
# 1. Carga del conjunto de datos imputado y limpieza inicial
# ------------------------------------------------------------------------------
ruta_datos <- if (file.exists("data/dataset_imputado.parquet")) {
  "data/dataset_imputado.parquet"
} else {
  "drive-download-20261215T213702Z-1-001/dataset_imputado.parquet"
}

datos <- read_parquet(ruta_datos) |>
  distinct() |>
  mutate(antiguedad = 2026 - anio)

cat("Publicaciones únicas cargadas:", nrow(datos), "\n")

# ------------------------------------------------------------------------------
# 2. Limpieza sistemática de precios de salida anómalos (errores de tabla 0 km)
# ------------------------------------------------------------------------------
# Detecta saltos bruscos (> 1,75 veces o < 0,55 veces la mediana del propio modelo)
# como los 124 Toyota Yaris 2024 matcheados al GR Yaris (95.631 dólares) o el
# error de escala en importados 2011-2013 (~0,20 veces su valor real).
mediana_por_modelo <- datos |>
  filter(anio >= 2011, anio <= 2025, !is.na(precio_0km_usd_oficial)) |>
  group_by(marca, modelo) |>
  summarise(mediana_salida_modelo = median(precio_0km_usd_oficial), .groups = "drop")

datos <- datos |>
  left_join(mediana_por_modelo, by = c("marca", "modelo")) |>
  mutate(razon_salida_modelo = precio_0km_usd_oficial / mediana_salida_modelo) |>
  filter(is.na(razon_salida_modelo) | (razon_salida_modelo >= 0.55 & razon_salida_modelo <= 1.75))

cat("Publicaciones tras limpiar precios de salida anómalos:", nrow(datos), "\n")

# ------------------------------------------------------------------------------
# 3. Construcción del deflactor sectorial propio (índice anual base 2025-2026)
# ------------------------------------------------------------------------------
referencia_actual <- datos |>
  filter(anio %in% c(2025, 2026), !is.na(precio_0km_usd_oficial)) |>
  group_by(marca, modelo) |>
  summarise(precio_0km_actual = median(precio_0km_usd_oficial), .groups = "drop")

datos <- datos |>
  left_join(referencia_actual, by = c("marca", "modelo"))

indice_anual <- datos |>
  filter(!is.na(precio_0km_actual), !is.na(precio_0km_usd_oficial),
         anio >= 2011, anio <= 2026) |>
  mutate(cociente = precio_0km_usd_oficial / precio_0km_actual) |>
  group_by(anio, marca, modelo) |>
  summarise(cociente_modelo = median(cociente), .groups = "drop") |>
  group_by(anio) |>
  summarise(indice_bruto = median(cociente_modelo), .groups = "drop")

base_actual <- mean(indice_anual$indice_bruto[indice_anual$anio %in% c(2025, 2026)])
indice_anual <- indice_anual |>
  mutate(indice_0km = indice_bruto / base_actual)

# Pérdida de valor respecto del precio de salida deflactado
datos <- datos |>
  left_join(indice_anual |> select(anio, indice_0km), by = "anio") |>
  mutate(
    precio_salida_deflactado = precio_0km_usd_oficial / indice_0km,
    perdida_valor = 1 - (precio_usd / precio_salida_deflactado)
  )

# ------------------------------------------------------------------------------
# 4. Selección de la cohorte analítica (usados reales + modelos activos n >= 20)
# ------------------------------------------------------------------------------
marcas_principales <- c(
  "Volkswagen", "Toyota", "Ford", "Peugeot", "Chevrolet", "Renault",
  "Fiat", "Honda", "Citroën", "BMW", "Mercedes-Benz", "Audi"
)
carrocerias_principales <- c(
  "Hatchback", "SUV", "Sedán", "Pick-Up", "Furgón", "Monovolumen"
)

datos_beta <- datos |>
  filter(
    !is.na(perdida_valor),
    antiguedad >= 1, antiguedad <= 15,
    kilometros >= 5000,
    perdida_valor > 0.005, perdida_valor < 0.995
  ) |>
  # Conservamos modelos con mercado activo (>= 20 publicaciones): retiene 97,3%
  # de los vehículos (60.243 autos en 256 modelos) y descarta 484 modelos de nicho.
  add_count(marca, modelo, name = "avisos_modelo_total") |>
  filter(avisos_modelo_total >= 20) |>
  mutate(
    antiguedad_centrada = antiguedad - 7,
    log_antiguedad = log(antiguedad),
    log_kilometros = log(kilometros / 100000),
    log_potencia   = log(pmax(potencia_hp, 40) / 120),
    cilindrada_centrada = pmin(pmax(cilindrada_l, 0.8), 5.0) - 1.6,
    es_automatica  = as.integer(transmision != "Manual"),
    es_diesel      = as.integer(combustible == "Diésel"),
    es_alta_gama   = as.integer(marca %in% c("BMW", "Mercedes-Benz", "Audi")),
    es_camioneta   = as.integer(carroceria == "Pick-Up"),
    es_suv         = as.integer(carroceria == "SUV"),
    marca_grupo = factor(
      ifelse(marca %in% marcas_principales, marca, "Otras"),
      levels = c("Volkswagen", setdiff(marcas_principales, "Volkswagen"), "Otras")
    ),
    carroceria_grupo = factor(
      ifelse(carroceria %in% carrocerias_principales, carroceria, "Otras"),
      levels = c("Hatchback", setdiff(carrocerias_principales, "Hatchback"), "Otras")
    )
  )

cat("Muestra final para regresión beta:", nrow(datos_beta), "vehículos en",
    n_distinct(paste(datos_beta$marca, datos_beta$modelo)), "modelos activos\n")
cat("Correlación entre antigüedad y kilómetros (Pearson):",
    round(cor(datos_beta$antiguedad, datos_beta$kilometros), 3), "\n")

# Partición entrenamiento (80%) y prueba (20%)
indices_entrenamiento <- sample(seq_len(nrow(datos_beta)), size = floor(0.80 * nrow(datos_beta)))
entrenamiento <- datos_beta[indices_entrenamiento, ]
prueba        <- datos_beta[-indices_entrenamiento, ]

# Volumen de publicaciones por modelo (oferta observada) calculado SOLO en entrenamiento
volumen_entrenamiento <- entrenamiento |>
  count(marca, modelo, name = "avisos_entrenamiento")

entrenamiento <- entrenamiento |>
  left_join(volumen_entrenamiento, by = c("marca", "modelo")) |>
  mutate(log_volumen = log(pmax(avisos_entrenamiento, 1) / 100))

prueba <- prueba |>
  left_join(volumen_entrenamiento, by = c("marca", "modelo")) |>
  mutate(log_volumen = log(pmax(coalesce(avisos_entrenamiento, 1L), 1) / 100))

# ------------------------------------------------------------------------------
# 5. Ajuste de modelos en R: lineal, beta fija, sin/con volumen e interacciones
# ------------------------------------------------------------------------------
formula_con_interacciones <- perdida_valor ~
  antiguedad_centrada + log_antiguedad + log_kilometros +
  log_potencia + cilindrada_centrada +
  es_automatica + es_diesel + thp_flag + powershift_flag + flag_imputado +
  carroceria_grupo + marca_grupo +
  log_kilometros:antiguedad_centrada +
  marca_grupo:antiguedad_centrada

# Modelo 1: Regresión lineal clásica (con interacciones)
modelo_lineal <- lm(formula_con_interacciones, data = entrenamiento)

# Modelo 2: Regresión beta con precisión constante (con interacciones)
modelo_beta_fija <- betareg(
  formula_con_interacciones,
  data = entrenamiento,
  link = "logit"
)

# Modelo 3: Regresión beta con precisión variable + volumen SIN interacciones
modelo_beta_sin_inter <- betareg(
  perdida_valor ~
    antiguedad_centrada + log_antiguedad + log_kilometros +
    log_potencia + cilindrada_centrada +
    es_automatica + es_diesel + thp_flag + powershift_flag + flag_imputado +
    carroceria_grupo + marca_grupo |
    antiguedad_centrada + log_potencia + flag_imputado +
    es_alta_gama + es_camioneta + es_suv + log_volumen,
  data = entrenamiento,
  link = "logit",
  link.phi = "log"
)

# Modelo 4a: Regresión beta con precisión variable + interacciones SIN volumen
modelo_beta_sin_vol <- betareg(
  perdida_valor ~
    antiguedad_centrada + log_antiguedad + log_kilometros +
    log_potencia + cilindrada_centrada +
    es_automatica + es_diesel + thp_flag + powershift_flag + flag_imputado +
    carroceria_grupo + marca_grupo +
    log_kilometros:antiguedad_centrada +
    marca_grupo:antiguedad_centrada |
    antiguedad_centrada + log_potencia + flag_imputado +
    es_alta_gama + es_camioneta + es_suv,
  data = entrenamiento,
  link = "logit",
  link.phi = "log"
)

# Modelo 4b (PRINCIPAL): Precisión variable + log_volumen + interacciones (50 parámetros)
modelo_beta_completo <- betareg(
  perdida_valor ~
    antiguedad_centrada + log_antiguedad + log_kilometros +
    log_potencia + cilindrada_centrada +
    es_automatica + es_diesel + thp_flag + powershift_flag + flag_imputado +
    carroceria_grupo + marca_grupo +
    log_kilometros:antiguedad_centrada +
    marca_grupo:antiguedad_centrada |
    antiguedad_centrada + log_potencia + flag_imputado +
    es_alta_gama + es_camioneta + es_suv + log_volumen,
  data = entrenamiento,
  link = "logit",
  link.phi = "log"
)

# ------------------------------------------------------------------------------
# 6. Salidas, pruebas de razón de verosimilitud y validación probabilística
# ------------------------------------------------------------------------------
summary(modelo_beta_completo)

# Pruebas de razón de verosimilitud (LRT)
lrtest(modelo_beta_sin_inter, modelo_beta_completo)
lrtest(modelo_beta_fija, modelo_beta_completo)
lrtest(modelo_beta_sin_vol, modelo_beta_completo)

AIC(modelo_lineal, modelo_beta_fija, modelo_beta_sin_inter,
    modelo_beta_sin_vol, modelo_beta_completo)
joint_tests(modelo_beta_completo)

# Evaluación fuera de muestra (conjunto de prueba)
pred_mu  <- predict(modelo_beta_completo, newdata = prueba, type = "response")
pred_phi <- predict(modelo_beta_completo, newdata = prueba, type = "precision")

cat(sprintf("\nConjunto de prueba -> Error absoluto medio: %.2f puntos | Correlación² (Pseudo R2): %.3f\n",
            mean(abs(prueba$perdida_valor - pred_mu)) * 100,
            cor(prueba$perdida_valor, pred_mu)^2))

# Residuos cuantílicos y cobertura real de bandas del 80% y 90%
pit <- pbeta(prueba$perdida_valor, pred_mu * pred_phi, (1 - pred_mu) * pred_phi)
residuos_cuantilicos <- qnorm(pmin(pmax(pit, 1e-6), 1 - 1e-6))
p10 <- qbeta(0.10, pred_mu * pred_phi, (1 - pred_mu) * pred_phi)
p90 <- qbeta(0.90, pred_mu * pred_phi, (1 - pred_mu) * pred_phi)
p05 <- qbeta(0.05, pred_mu * pred_phi, (1 - pred_mu) * pred_phi)
p95 <- qbeta(0.95, pred_mu * pred_phi, (1 - pred_mu) * pred_phi)

cat(sprintf("Residuos cuantílicos -> media: %.3f | desvío estándar: %.3f\n",
            mean(residuos_cuantilicos), sd(residuos_cuantilicos)))
cat(sprintf("Cobertura en prueba  -> banda 80%%: %.1f%% | banda 90%%: %.1f%%\n",
            mean(prueba$perdida_valor >= p10 & prueba$perdida_valor <= p90) * 100,
            mean(prueba$perdida_valor >= p05 & prueba$perdida_valor <= p95) * 100))

# Gráfico Q-Q normal de residuos cuantílicos en prueba
# qqnorm(residuos_cuantilicos, main = "Gráfico Q-Q de residuos cuantílicos en prueba"); abline(0, 1, col = "red")

# ------------------------------------------------------------------------------
# 7. Simulación transversal unificada: 20.000 dólares, 3 años, 15.000 km/año
# ------------------------------------------------------------------------------
simular_compra_usado <- function(modelo, marca, carroceria, antiguedad_hoy, kilometros_hoy,
                                 potencia_hp, cilindrada_l, volumen_modelo = 400,
                                 es_automatica = 1, es_diesel = 0,
                                 thp_flag = 0, powershift_flag = 0,
                                 presupuesto_usd = 20000, horizonte = 3, km_anuales = 15000) {
  armar_fila <- function(a, k) {
    tibble(
      antiguedad_centrada = a - 7,
      log_antiguedad = log(a),
      log_kilometros = log(k / 100000),
      log_potencia = log(pmax(potencia_hp, 40) / 120),
      cilindrada_centrada = pmin(pmax(cilindrada_l, 0.8), 5.0) - 1.6,
      es_automatica = es_automatica,
      es_diesel = es_diesel,
      thp_flag = thp_flag,
      powershift_flag = powershift_flag,
      flag_imputado = 0,
      es_alta_gama = as.integer(marca %in% c("BMW", "Mercedes-Benz", "Audi")),
      es_camioneta = as.integer(carroceria == "Pick-Up"),
      es_suv = as.integer(carroceria == "SUV"),
      log_volumen = log(pmax(volumen_modelo, 1) / 100),
      marca_grupo = factor(ifelse(marca %in% marcas_principales, marca, "Otras"),
                           levels = levels(entrenamiento$marca_grupo)),
      carroceria_grupo = factor(ifelse(carroceria %in% carrocerias_principales, carroceria, "Otras"),
                                levels = levels(entrenamiento$carroceria_grupo))
    )
  }
  mu_hoy   <- predict(modelo, newdata = armar_fila(antiguedad_hoy, kilometros_hoy), type = "response")
  fila_fut <- armar_fila(antiguedad_hoy + horizonte, kilometros_hoy + horizonte * km_anuales)
  mu_fut   <- predict(modelo, newdata = fila_fut, type = "response")
  phi_fut  <- predict(modelo, newdata = fila_fut, type = "precision")
  sd_fut   <- sqrt(mu_fut * (1 - mu_fut) / (1 + phi_fut)) * 100

  perdida_tenencia <- (mu_fut - mu_hoy) / (1 - mu_hoy)
  perdida_dolares  <- presupuesto_usd * perdida_tenencia

  tibble(
    perdida_tenencia_porcentaje = round(perdida_tenencia * 100, 1),
    perdida_dolares = round(perdida_dolares, 0),
    valor_reventa_dolares = round(presupuesto_usd - perdida_dolares, 0),
    precision_phi = round(phi_fut, 1),
    desvio_condicional_pp = round(sd_fut, 1)
  )
}

cat("\nSimulación transversal unificada — 20.000 dólares (3 años, 15.000 km/año):\n")
cat("- Toyota Yaris Hatchback 2022 (43.000 km, volumen 446):\n")
print(simular_compra_usado(modelo_beta_completo, "Toyota", "Hatchback", 4, 43000, 107, 1.5, volumen_modelo = 446))
cat("- Toyota Corolla Sedán 2021 (90.000 km, volumen 1.226):\n")
print(simular_compra_usado(modelo_beta_completo, "Toyota", "Sedán", 5, 90000, 140, 1.8, volumen_modelo = 1226))
cat("- Volkswagen Vento / Golf 2018 (99.000 km, volumen 442):\n")
print(simular_compra_usado(modelo_beta_completo, "Volkswagen", "Hatchback", 8, 99000, 150, 1.4, volumen_modelo = 442))
cat("- Volkswagen Nivus / T-Cross 2022 (54.000 km, volumen 215):\n")
print(simular_compra_usado(modelo_beta_completo, "Volkswagen", "SUV", 4, 54000, 116, 1.0, volumen_modelo = 215))
cat("- Ford Ranger Camioneta 2018 (135.000 km, volumen 1.481, manual diésel):\n")
print(simular_compra_usado(modelo_beta_completo, "Ford", "Pick-Up", 8, 135000, 200, 3.2, volumen_modelo = 1481, es_automatica = 0, es_diesel = 1))
cat("- Peugeot 2008 / 3008 THP 2020 (78.000 km, volumen 415):\n")
print(simular_compra_usado(modelo_beta_completo, "Peugeot", "Monovolumen", 6, 78000, 165, 1.6, volumen_modelo = 415, thp_flag = 1))
