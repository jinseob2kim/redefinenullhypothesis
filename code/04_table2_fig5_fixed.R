## Table 2 and Figure 5: fixed effects near the threshold. Uncertainty-adjusted test (c = 0.1),
## Hodges-Lehmann test, interval criterion, conventional test, and TOST (exact values and simulation)
source("00_setup.R")

c0 <- 0.1
delta0 <- za * c0
n_t2 <- c(200, 2000, 20000)
ratio <- c(0.5, 0.9, 1, 1.1, 1.5)
procs <- c("Uncertainty-adjusted", "Hodges-Lehmann", "Interval criterion")

crit <- rbindlist(lapply(n_t2, function(nn) {
  data.table(n = nn, Procedure = procs, k = c(k_unc(nn, c0), k_hl(nn, delta0), k_ci(nn, c0)))
}))
t2_exact <- crit[, .(ratio = ratio, exact = prej(ratio * delta0, n, k)), by = .(n, Procedure)]

# Simulation: for each replicate, the mean of n standard normal errors is shared across effects and procedures
set.seed(2024)
nsim <- 10000
t2_sim <- rbindlist(lapply(n_t2, function(nn) {
  ebar <- replicate(nsim, mean(rnorm(nn)))
  crit[n == nn, .(ratio = ratio, sim = sapply(ratio, function(r) mean(abs(r * delta0 + ebar) > k))),
       by = .(n, Procedure)]
}))
t2 <- merge(t2_exact, t2_sim, by = c("n", "Procedure", "ratio"))
t2[, mc_z := (sim - exact) / sqrt(exact * (1 - exact) / nsim)]
fwrite(t2, file.path(out_dir, "table2_fixed.csv"))
print(dcast(t2, n + Procedure ~ ratio, value.var = "exact"), digits = 3)
cat("Largest |simulated - exact| in MC SE units (exact rates in (0.001, 0.999)):",
    t2[exact > 1e-3 & exact < 1 - 1e-3, max(abs(mc_z))], "\n")
print(crit)

# Figure 5: exact rejection curves
oc <- CJ(n = n_t2, d = seq(0, 0.4, by = 0.001))
oc[, `:=`(
  Conventional = prej(d, n, za / sqrt(n)),
  Uncertainty = prej(d, n, k_unc(n, c0)),
  Interval = prej(d, n, k_ci(n, c0)),
  TOST = pmax(0, pnorm(sqrt(n) * (delta0 - d) - qnorm(0.95)) - pnorm(sqrt(n) * (-delta0 - d) + qnorm(0.95)))
)]
oc[, HL := prej(d, n, k_hl(n[1], delta0)), by = n]

oc_long <- melt(oc, id.vars = c("n", "d"), variable.name = "Procedure", value.name = "Rate")
oc_long[, Procedure := factor(Procedure, levels = c("Conventional", "Uncertainty", "HL", "Interval", "TOST"),
                              labels = c("Conventional test (point null)",
                                         "Uncertainty-adjusted test (c = 0.1)",
                                         "Hodges-Lehmann test",
                                         "Interval criterion",
                                         "TOST (equivalence established)"))]
fwrite(oc, file.path(out_dir, "fig5_curves.csv"))

fig5 <- ggplot(oc_long, aes(d, Rate, color = Procedure, linetype = Procedure)) +
  geom_line(linewidth = 0.7) +
  geom_vline(xintercept = delta0, linetype = "dashed", alpha = 0.5) +
  geom_hline(yintercept = 0.05, linetype = "dotted", alpha = 0.7) +
  facet_wrap(~n, labeller = label_bquote(cols = italic(n) == .(lab_mdpi(n)))) +
  scale_x_continuous(expression("True effect" ~ italic(d)), breaks = seq(0, 0.4, by = 0.1), labels = lab_mdpi) +
  scale_y_continuous("Rejection rate", limits = c(0, 1), labels = lab_mdpi) +
  scale_color_brewer(palette = "Set1") +
  scale_linetype_manual(values = c("solid", "solid", "longdash", "dotdash", "twodash")) +
  theme(legend.position = "bottom", legend.title = element_blank()) +
  guides(color = guide_legend(nrow = 2), linetype = guide_legend(nrow = 2))
ggsave(file.path(out_dir, "fig5_fixed.pdf"), fig5, width = 8, height = 4.5)
