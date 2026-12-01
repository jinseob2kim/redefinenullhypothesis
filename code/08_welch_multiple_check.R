## Checks quoted in the text
##   Section 2.4.3: size of the unequal-variance extension (Equations eq-welch, eq-nuwelch)
##                  under the distributional null, 24 scenarios x 20,000 replicates
##   Section 5.3  : uncertainty for m hypotheses, c_m = c z_{1-a/(2m)} / z_{1-a/2} (Equation eq-cm)
##   Section 3.2  : rejection rate at the boundary of the t-based Hodges-Lehmann p-value with estimated se
source("00_setup.R")

# Section 2.4.3
set.seed(2024)
welch_grid <- CJ(design = c("5,5", "6,15", "10,40", "40,10"), sd_ratio = c(1, 2, 4), tau = c(0.25, 1))
welch_grid[, c("n1", "n2") := tstrsplit(design, ",", type.convert = TRUE)]
welch_grid[, rate := mapply(function(n1, n2, sd_ratio, tau) {
  mean(replicate(20000, {
    D <- rnorm(1, 0, tau)
    x1 <- rnorm(n1, D, 1)
    x2 <- rnorm(n2, 0, sd_ratio)
    v1 <- var(x1) / n1
    v2 <- var(x2) / n2
    nu <- (v1 + v2 + tau^2)^2 / (v1^2 / (n1 - 1) + v2^2 / (n2 - 1))
    abs(mean(x1) - mean(x2)) / sqrt(v1 + v2 + tau^2) > qt(0.975, nu)
  }))
}, n1, n2, sd_ratio, tau)]
fwrite(welch_grid, file.path(out_dir, "welch_check.csv"))
print(welch_grid)
cat("Range of rejection rates:", range(welch_grid$rate), "\n")

# Section 5.3: c_m / c, and family-wise error rate (FWER) under the global point null and the
# global distributional null (m independent tests, exact values)
mult <- CJ(m = c(10, 1e3, 1e6), nc2 = c(0.1, 0.5, 1, 2, 10, 100))
mult[, `:=`(ratio = c_m(1, m), bonferroni = 0.05 / m)]
mult[, rate_point := 2 * pnorm(-za * sqrt(1 + nc2 * ratio^2))]
mult[, rate_dist := 2 * pnorm(-za * sqrt((1 + nc2 * ratio^2) / (1 + nc2)))]
mult[, `:=`(fwer_point = -expm1(m * log1p(-rate_point)), fwer_dist = -expm1(m * log1p(-rate_dist)))]
# exact sufficient-and-necessary condition for rate_point <= alpha/m: nc^2 >= 1 - (z_{1-a/2} / z_{1-a/(2m)})^2
mult[, nc2_needed := 1 - (za / qnorm(1 - 0.05 / (2 * m)))^2]
# nc^2 >= 1 implies z_{1-a/2} sqrt(1 + n c_m^2) >= z_{1-a/(2m)}, i.e. per-test rate <= alpha/m
stopifnot(mult[nc2 >= 1, all(rate_point <= bonferroni)])
stopifnot(mult[, all((rate_point <= bonferroni * (1 + 1e-12)) == (nc2 >= nc2_needed))])
fwrite(mult, file.path(out_dir, "multiple_cm.csv"))
print(mult, digits = 3)

# Section 3.2: t-based Hodges-Lehmann p-value with an estimated standard error. At the boundary
# (true effect = delta), (est - delta)/se ~ t_df, so the rejection rate should be close to alpha.
set.seed(2024)
hl_size <- CJ(df = c(5, 20, 181, 187), ncp = c(0.5, 0.9, 2, 5))
hl_size[, rate := mapply(function(df, ncp) {
  # true se = 1 and delta = ncp; p_hl as in thr_tests() with the estimated se
  est <- rnorm(2e5, ncp, 1)
  se_hat <- sqrt(rchisq(2e5, df) / df)
  mean(pt((ncp - abs(est)) / se_hat, df) + pt((-ncp - abs(est)) / se_hat, df) < 0.05)
}, df, ncp)]
hl_size[, mc_se := sqrt(0.05 * 0.95 / 2e5)]
fwrite(hl_size, file.path(out_dir, "hl_boundary_size.csv"))
print(hl_size)
cat("Range of boundary rejection rates:", range(hl_size$rate), "\n")
