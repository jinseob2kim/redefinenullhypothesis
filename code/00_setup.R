## Common setup: packages, core functions, output directory
## Sourced by every numbered script. Run scripts from the code/ directory.
library(data.table)
library(magrittr)
library(ggplot2)
library(scales)

out_dir <- "output"
dir.create(out_dir, showWarnings = FALSE)

za <- qnorm(0.975)

# Reverse log transformation for p-value axes
reverselog_trans <- function(base = exp(1)) {
  trans <- function(x) -log(x, base)
  inv <- function(x) base^(-x)
  trans_new(paste0("reverselog-", format(base)), trans, inv,
            log_breaks(base = base),
            domain = c(1e-100, Inf))
}

# Uncertainty-adjusted p-value for a one-sample z statistic: z shrunk by sqrt(1 + n c^2) (Equation eq-zc)
CalP_uncertainty <- function(z, n, c) {
  zval <- z / sqrt(1 + n * c^2)
  2 * pnorm(-abs(zval))
}

# Rejection probability P(|dhat| > k | d) with dhat ~ N(d, 1/n) (Equation eq-power)
prej <- function(d, n, k) pnorm(sqrt(n) * (d - k)) + pnorm(-sqrt(n) * (d + k))

# Critical values on the standardized scale (Section 2.5)
k_unc <- function(n, c, alpha = 0.05) qnorm(1 - alpha/2) * sqrt(1/n + c^2)   # uncertainty-adjusted
k_ci <- function(n, c, alpha = 0.05) qnorm(1 - alpha/2) * (1/sqrt(n) + c)     # interval criterion
k_hl <- function(n, delta, alpha = 0.05) {                                    # Hodges-Lehmann
  sapply(n, function(nn) uniroot(function(C) prej(delta, nn, C) - alpha,
                                 c(delta, delta + 10/sqrt(nn)), tol = 1e-12)$root)
}

# Required sample size for power 1 - beta at true effect d (Equation eq-n, Section 4.3).
# No division by A = z_{1-a/2}^2 - z_{1-b}^2, so it holds for any target power in [0.5, 1),
# including A <= 0; NA when d <= z_{1-a/2} c.
SampleNew <- function(d, c, alpha = 0.05, beta = 0.2) {
  stopifnot(all(beta > 0 & beta <= 0.5))
  za <- qnorm(1 - alpha/2)
  zb <- qnorm(1 - beta)
  ifelse(d > za * c,
         ((zb * d + za * sqrt(pmax(d^2 - (za^2 - zb^2) * c^2, 0))) / (d^2 - za^2 * c^2))^2,
         NA_real_)
}

# Tests for a threshold delta on the parameter scale (Section 3.2); df = Inf gives normal references
#   p_tau : uncertainty-adjusted test, tau = delta / z_{1-a/2}, Satterthwaite df nu (1 + tau^2/se^2)^2
#   p_hl  : Hodges-Lehmann test of |theta| <= delta with the estimated se:
#           F_df((delta - |est|)/se) + F_df((-delta - |est|)/se); (est - delta)/se ~ t_df at the boundary
#   p_tost: two one-sided tests of |theta| >= delta
thr_tests <- function(est, se, df, delta, alpha = 0.05) {
  tau <- delta / qnorm(1 - alpha/2)
  nu_tau <- df * (1 + tau^2 / se^2)^2
  W <- est / sqrt(se^2 + tau^2)
  list(p_tau = 2 * pt(-abs(W), nu_tau),
       p_hl = pt((delta - abs(est)) / se, df) + pt((-delta - abs(est)) / se, df),
       p_tost = max(pt((est + delta) / se, df, lower.tail = FALSE), pt((delta - est) / se, df, lower.tail = FALSE)),
       nu_tau = nu_tau,
       crit = qt(1 - alpha/2, nu_tau) * sqrt(se^2 + tau^2))
}

# Largest threshold at which a test still rejects (delta*, Equation eq-dstar)
dstar <- function(est, se, df, test = c("p_tau", "p_hl"), alpha = 0.05) {
  test <- match.arg(test)
  f <- function(delta) thr_tests(est, se, df, delta, alpha = alpha)[[test]] - alpha
  # p_tau need not be monotone in delta for small df (nu_tau grows with delta). Scan grid intervals
  # from the right, checking the grid point and the local minimum inside each interval, so that
  # narrow rejection intervals between grid points are found; then take the root to the right.
  if (est == 0) return(NA_real_)
  grid <- seq(0, abs(est), length.out = 401)
  fg <- sapply(grid, f)
  for (i in rev(seq_len(length(grid) - 1))) {
    m <- optimize(f, c(grid[i], grid[i + 1]), tol = 1e-12)
    if (min(fg[i], m$objective) < 0) {
      x <- if (m$objective < fg[i]) m$minimum else grid[i]
      return(uniroot(f, c(x, grid[i + 1]), tol = 1e-12)$root)
    }
  }
  NA_real_
}

# Uncertainty for m hypotheses (Equation eq-cm, Section 5.3)
c_m <- function(c, m, alpha = 0.05) c * qnorm(1 - alpha / (2 * m)) / qnorm(1 - alpha/2)

# Tick labels in MDPI style: true minus sign (U+2212); thousands separators only for 5+ digits
lab_mdpi <- function(x) {
  s <- format(x, trim = TRUE, scientific = FALSE)
  big <- !is.na(x) & abs(x) >= 10000
  s[big] <- formatC(x[big], format = "d", big.mark = ",")
  gsub("-", "\u2212", s, fixed = TRUE)
}

theme_set(theme_bw(base_size = 12))
