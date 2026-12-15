## Figure 6: required sample size (Equation eq-n, Section 4.3) and checks of the formula
source("00_setup.R")

sn <- CJ(d = seq(0.05, 1, by = 0.001), c = c(0, 0.01, 0.05, 0.1, 0.2))
sn[, N := SampleNew(d, c)]

fig6 <- ggplot(sn[N <= 50000 & !is.na(N)], aes(d, N, colour = factor(c))) +
  geom_line(linewidth = 0.8) +
  labs(color = expression(italic(c))) +
  scale_y_log10("Required sample size", breaks = c(10, 100, 1000, 10000), labels = lab_mdpi) +
  scale_x_log10("True effect (d)", breaks = c(0.05, 0.1, 0.2, 0.5, 1), labels = lab_mdpi) +
  scale_color_brewer(palette = "Set1")
ggsave(file.path(out_dir, "fig6_samplesize.pdf"), fig6, width = 8, height = 5)

# (a) c = 0 reduces to the conventional formula
stopifnot(isTRUE(all.equal(SampleNew(c(0.1, 0.3, 0.5), 0),
                           ((qnorm(0.975) + qnorm(0.8)) / c(0.1, 0.3, 0.5))^2)))

# (b) Any power, including A = z_{1-a/2}^2 - z_{1-b}^2 <= 0 (power >= 0.975):
#     the exact power (Equation eq-power) at the unrounded n equals the target up to the neglected tail
high <- CJ(d = c(0.3, 0.5), c = c(0, 0.05, 0.1), power = c(0.8, 0.975, 0.99, 0.999))
high[, n := SampleNew(d, c, beta = 1 - power)]
high[, power_exact := prej(d, n, k_unc(n, c))]
high[, neglected_bound := pnorm(-2 * za - qnorm(power))]
stopifnot(high[, all(power_exact - power >= 0 & power_exact - power <= neglected_bound + 1e-12)])
fwrite(high, file.path(out_dir, "samplesize_highpower.csv"))
print(high, digits = 6)

# (c) Simulation check at n = ceiling(formula): one-sample z-test (sigma = 1), 50,000 replicates
set.seed(2024)
nsim <- 50000
check <- data.table(d = c(0.3, 0.25, 0.2, 0.5, 0.1), c = c(0.1, 0.1, 0.05, 0.1, 0.02))
check[, n_formula := SampleNew(d, c)]
check[, n_used := ceiling(n_formula)]
check[, power_exact := prej(d, n_used, k_unc(n_used, c))]
check[, power_sim := mapply(function(d, c, n) {
  mean(replicate(nsim, CalP_uncertainty(mean(rnorm(n, mean = d, sd = 1)) * sqrt(n), n, c) < 0.05))
}, d, c, n_used)]
check[, mc_se := sqrt(power_sim * (1 - power_sim) / nsim)]
fwrite(check, file.path(out_dir, "samplesize_verification.csv"))
print(check, digits = 4)
