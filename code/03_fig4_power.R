## Figure 4: power of the uncertainty-adjusted test, exact curves (Equation eq-power) and simulation
source("00_setup.R")

set.seed(2024)
nsim <- 5000

sim_power <- function(n, d, c, nsim = 5000) {
  rejections <- replicate(nsim, {
    x <- rnorm(n, mean = d, sd = 1)
    z <- mean(x) / (1/sqrt(n))
    CalP_uncertainty(z, n, c) < 0.05
  })
  mean(rejections)
}

d_vals <- c(0.1, 0.2, 0.3, 0.5)
c_vals <- c(0, 0.05, 0.1)
power_data <- CJ(n = c(20, 50, 100, 200, 500, 1000, 2000), d = d_vals, c = c_vals)
power_data[, power := mapply(sim_power, n, d, c, MoreArgs = list(nsim = nsim))]
power_data[, `:=`(exact = prej(d, n, k_unc(n, c)), mc_se = sqrt(power * (1 - power) / nsim))]
fwrite(power_data, file.path(out_dir, "fig4_power.csv"))

power_exact <- CJ(n = 10^seq(1, 5, by = 0.02), d = d_vals, c = c_vals)
power_exact[, power := prej(d, n, k_unc(n, c))]

fig4 <- ggplot(power_exact, aes(n, power, color = factor(c), linetype = factor(c))) +
  geom_line(linewidth = 0.8) +
  geom_point(data = power_data, size = 1.6) +
  facet_wrap(~d, ncol = 2, labeller = label_bquote(cols = "True effect" ~ italic(d) == .(d))) +
  scale_x_log10("Sample size (n)", breaks = 10^(1:5), labels = lab_mdpi) +
  scale_y_continuous("Power", limits = c(0, 1), labels = lab_mdpi) +
  labs(color = expression(italic(c)), linetype = expression(italic(c))) +
  geom_hline(yintercept = 0.8, linetype = "dashed", alpha = 0.5) +
  scale_color_brewer(palette = "Set1") +
  theme(legend.position = "bottom")
ggsave(file.path(out_dir, "fig4_power.pdf"), fig4, width = 8, height = 5.5)

cat("Max power for d = 0.1, c = 0.1:", power_exact[d == 0.1 & c == 0.1, max(power)], "\n")
cat("Largest |simulated - exact| in MC SE units:",
    power_data[exact > 0 & exact < 1, max(abs(power - exact) / sqrt(exact * (1 - exact) / nsim))], "\n")
