## Section 3.2 (large sample): US natality 2023 public-use file (NCHS)
## Downloads the 230 MB zip once into code/data/, extracts five fields, and writes
## group summaries (n, mean, SD of birth weight) used by Table 3.
## Requires the command-line tools `unzip` and `cut` (Linux/macOS; on Windows use Git Bash or Rtools).
source("00_setup.R")

url <- "https://ftp.cdc.gov/pub/Health_Statistics/NCHS/Datasets/DVS/natality/Nat2023us.zip"
dir.create("data", showWarnings = FALSE)
zip_file <- file.path("data", "Nat2023us.zip")
if (!file.exists(zip_file)) download.file(url, zip_file, mode = "wb")

# Field positions (2023 Natality User Guide): DOB_WK 23 (1 = Sunday, 7 = Saturday),
# CIG_REC 269 (Y/N/U), DPLURAL 454 (1 = single), SEX 475 (M/F), DBWT 504-507 (grams; 9999 = not stated)
a <- fread(cmd = sprintf("unzip -p %s | cut -c23,269,454,475,504-507", shQuote(zip_file)),
           header = FALSE, colClasses = "character", sep = "\n")[[1]]
nat <- data.table(wk = as.integer(substr(a, 1, 1)), cig = substr(a, 2, 2), plural = substr(a, 3, 3),
                  sex = substr(a, 4, 4), bwt = as.integer(substr(a, 5, 8)))
rm(a)

n_records <- nrow(nat)
s <- nat[plural == "1" & bwt != 9999 & cig %in% c("Y", "N")]
s[, `:=`(smoke = cig == "Y", weekend = wk %in% c(1, 7), male = sex == "M")]

natality_summary <- rbindlist(lapply(c("smoke", "weekend", "male"), function(v) {
  s[, .(n = .N, mean = mean(bwt), sd = sd(bwt)), keyby = .(group = get(v))][, comparison := v]
}))[, `:=`(n_records = n_records, n_analyzed = nrow(s))]
setcolorder(natality_summary, c("comparison", "group"))

fwrite(natality_summary, file.path(out_dir, "natality2023_summary.csv"))
print(natality_summary)
