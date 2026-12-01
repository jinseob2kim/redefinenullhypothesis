## Table 3 and Section 3.2: birth weight examples with the threshold delta = 100 g (tau = 51 g)
##   small sample: MASS::birthwt (unadjusted two-sample t-test and adjusted linear regression)
##   large sample: US natality 2023 group summaries from 05_natality_data.R
source("00_setup.R")
data(birthwt, package = "MASS")

delta_g <- 100
tau_g <- delta_g / za

bw <- data.table(birthwt)
bw[, `:=`(race = factor(race, labels = c("White", "Black", "Other")), ptd = as.integer(ptl > 0))]

# Small sample (smokers minus non-smokers)
n1 <- bw[smoke == 1, .N]
n2 <- bw[smoke == 0, .N]
pooled_sd <- sqrt(((n1 - 1) * bw[smoke == 1, var(bwt)] + (n2 - 1) * bw[smoke == 0, var(bwt)]) / (n1 + n2 - 2))
fit_adj <- lm(bwt ~ smoke + age + lwt + race + ptd + ht, data = bw)
co_adj <- summary(fit_adj)$coefficients["smoke", ]

# Large sample: natality group summaries
nat <- fread(file.path(out_dir, "natality2023_summary.csv"))
nat_diff <- function(v) {
  g1 <- nat[comparison == v & group == TRUE]
  g0 <- nat[comparison == v & group == FALSE]
  data.table(est = g1$mean - g0$mean, se = sqrt(g1$sd^2 / g1$n + g0$sd^2 / g0$n))
}

real <- rbindlist(list(
  data.table(id = "bw_unadj", est = bw[smoke == 1, mean(bwt)] - bw[smoke == 0, mean(bwt)],
             se = pooled_sd * sqrt(1/n1 + 1/n2), df = n1 + n2 - 2),
  data.table(id = "bw_adj", est = co_adj[["Estimate"]], se = co_adj[["Std. Error"]], df = fit_adj$df.residual),
  data.table(id = "nat_smoke", nat_diff("smoke"), df = Inf),
  data.table(id = "nat_weekend", nat_diff("weekend"), df = Inf),
  data.table(id = "nat_male", nat_diff("male"), df = Inf)
))
real[, `:=`(lo = est - qt(0.975, df) * se, hi = est + qt(0.975, df) * se, p_conv = 2 * pt(-abs(est / se), df),
            log10_p_conv = (log(2) + pt(-abs(est / se), df, log.p = TRUE)) / log(10))]
real[, c("p_tau", "p_hl", "p_tost", "nu_tau", "crit") := thr_tests(est, se, df, delta_g), by = id]
real[, `:=`(dstar_tau = dstar(est, se, df, "p_tau"), dstar_hl = dstar(est, se, df, "p_hl")), by = id]
fwrite(real, file.path(out_dir, "table3_realdata.csv"))
print(real, digits = 4)

# Section 3.2: implied tau under the one-sample shrinkage with c = 0.1 and n = 189
implied_tau <- data.table(design = c("two-sample t-test: c * pooled SD", "regression: c * sqrt(n) * se(beta)"),
                          tau = c(0.1 * pooled_sd, 0.1 * sqrt(nrow(bw)) * co_adj[["Std. Error"]]))
fwrite(implied_tau, file.path(out_dir, "birthwt_implied_tau.csv"))
print(implied_tau)
