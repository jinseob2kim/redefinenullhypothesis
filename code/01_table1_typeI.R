## Table 1: rejection rates under the point null, the distributional null (split by |mu| < delta),
## and a fixed effect at the threshold |mu| = delta. Exact values and simulation (10,000 replicates).
source("00_setup.R")

set.seed(2024)
nsim <- 10000

sim_typeI <- function(n, c, nsim = 10000) {
  delta <- za * c
  rejections <- replicate(nsim, {
    # Point null: mu = 0
    x <- rnorm(n, mean = 0, sd = 1)
    z_point <- mean(x) * sqrt(n)
    # Distributional null: mu ~ N(0, c^2), sigma = 1
    mu <- rnorm(1, mean = 0, sd = c)
    y <- rnorm(n, mean = mu, sd = 1)
    z_dist <- mean(y) * sqrt(n)
    rej_dist <- CalP_uncertainty(z_dist, n, c) < 0.05
    c(point = CalP_uncertainty(z_point, n, c) < 0.05,
      dist = rej_dist,
      dist_in = rej_dist & abs(mu) < delta,
      dist_out = rej_dist & abs(mu) >= delta)
  })
  data.table(n = n, c = c,
             Point = mean(rejections["point", ]),
             Distributional = mean(rejections["dist", ]),
             Dist_in = mean(rejections["dist_in", ]),
             Dist_out = mean(rejections["dist_out", ]))
}

# c = 0 is kept in the loop so that the random number stream matches the manuscript
scenarios <- CJ(n = c(30, 100, 500, 1000, 5000), c = c(0, 0.01, 0.05, 0.1))
results_typeI <- rbindlist(lapply(1:nrow(scenarios), function(i) {
  sim_typeI(scenarios$n[i], scenarios$c[i], nsim)
}))[c > 0]

# Fixed effect at the threshold
set.seed(2024)
results_typeI[, Boundary := mapply(function(n, c) {
  mean(replicate(nsim, CalP_uncertainty(mean(rnorm(n, mean = za * c, sd = 1)) * sqrt(n), n, c) < 0.05))
}, n, c)]

# Exact values
split_exact <- function(n, c) {
  f <- function(mu) prej(mu, n, k_unc(n, c)) * dnorm(mu, 0, c)
  c(inside = 2 * integrate(f, 0, za * c, rel.tol = 1e-10)$value,
    outside = 2 * integrate(f, za * c, Inf, rel.tol = 1e-10)$value)
}
results_typeI[, `:=`(
  nc2 = n * c^2,
  Point_exact = prej(0, n, k_unc(n, c)),
  Dist_exact = 0.05,
  Dist_in_exact = mapply(function(n, c) split_exact(n, c)[["inside"]], n, c),
  Dist_out_exact = mapply(function(n, c) split_exact(n, c)[["outside"]], n, c),
  Boundary_exact = prej(za * c, n, k_unc(n, c))
)]

# Simulated minus exact, in Monte Carlo standard errors
mc_z <- results_typeI[, .(
  Point = (Point - Point_exact) / pmax(sqrt(Point_exact * (1 - Point_exact) / nsim), 1e-12),
  Dist = (Distributional - Dist_exact) / sqrt(Dist_exact * (1 - Dist_exact) / nsim),
  Boundary = (Boundary - Boundary_exact) / sqrt(Boundary_exact * (1 - Boundary_exact) / nsim))]

fwrite(results_typeI, file.path(out_dir, "table1_typeI.csv"))
print(results_typeI, digits = 3)
cat("Largest |simulated - exact| in MC SE units (Point rows with exact < 1e-6 excluded):\n")
print(sapply(mc_z[results_typeI$Point_exact > 1e-6], function(x) max(abs(x))))
