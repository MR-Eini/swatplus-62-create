# Checks of the create.5 changes on a small model with tile drains and wetlands.
#   Rscript create5_checks.R <exe> <TxtInOut> <empty work directory>
# The model is copied; it needs a print.prt with one row per object.
a <- commandArgs(TRUE); exe <- normalizePath(a[1], "/"); base <- a[2]; out <- a[3]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
files <- list.files(base, full.names = TRUE)
files <- files[!dir.exists(files) & !grepl("[.]exe$|fort[.]|_(yr|aa|mon|day)[.](txt|csv)$", files)]
new_par <- c(tile_orgn = "hru 0 200 mg/l", tile_orgp = "hru 0 200 mg/l", wet_nsolr = "hru 0 1 m/day",
             wet_nsetlr = "hru 0 1 m/day", wet_solnstl = "hru 0 1 none")

run <- function(name, chg = NULL, til_to_ru = FALSE) {
  d <- file.path(out, name); dir.create(d); file.copy(files, d)
  f <- function(x) file.path(d, x)
  t <- readLines(f("time.sim")); t[3] <- "0 2004 0 2007 0"; writeLines(t, f("time.sim"))
  p <- readLines(f("print.prt")); p[3] <- "1 0 0 0 0 1"
  i <- (grep("^objects", p) + 1):length(p)
  p[i] <- sub("^(\\S+).*", "\\1 n n y n", p[i]); writeLines(p, f("print.prt"))
  # limits: add the new parameters if the file does not have them yet
  cp <- readLines(f("cal_parms.cal"), warn = FALSE); cp <- cp[nzchar(trimws(cp))]
  add <- setdiff(names(new_par), sub("^(\\S+).*", "\\1", cp))
  cp <- c(cp, paste(add, new_par[add])); cp[2] <- length(cp) - 3; writeLines(cp, f("cal_parms.cal"))
  if (til_to_ru) {   # send the drains to the unit that gets the surface runoff, not to the channel
    rc <- readLines(f("rout_unit.con"))
    rc <- sub("^(.*?)( ru +)([0-9]+)( +sur +1[.]0*.*?) sdc +[0-9]+ +til ", "\\1\\2\\3\\4\\2\\3 til ", rc, perl = TRUE)
    writeLines(rc, f("rout_unit.con"))
  }
  if (!is.null(chg)) {
    writeLines(c("test", length(chg), "name chg_typ chg_val conds lyr1 lyr2 year1 year2 day1 day2 obj_tot",
                 paste(names(chg), "absval", chg, "0 0 0 0 0 0 0 0")), f("calibration.cal"))
    io <- readLines(f("file.cio")); k <- grep("^chg", io); w <- strsplit(trimws(io[k]), " +")[[1]]
    w[3] <- "calibration.cal"; io[k] <- paste(w, collapse = " "); writeLines(io, f("file.cio"))
  }
  old <- setwd(d); on.exit(setwd(old))
  log <- suppressWarnings(system2(exe, stdout = TRUE, stderr = TRUE))
  if (!any(grepl("successfully completed", log))) stop(name, ": run failed\n", paste(tail(log, 5), collapse = "\n"))
  d
}
read_out <- function(d, f) {
  x <- readLines(file.path(d, f)); h <- strsplit(trimws(x[2]), " +")[[1]]
  k <- grep("^ *[0-9]", x); k <- k[k > 2]
  v <- do.call(rbind, lapply(strsplit(trimws(x[k]), " +"), `[`, seq_along(h)))
  as.data.frame(v, stringsAsFactors = FALSE) |> setNames(make.unique(h)) |> type.convert(as.is = TRUE)
}
res <- logical()
check <- function(what, got, want, tol = 0.01) {
  ok <- isTRUE(abs(got - want) <= tol * max(abs(want), 1e-9)); res[what] <<- ok
  cat(sprintf("%-4s %-62s got %.5g, expected %.5g\n", if (ok) "ok" else "FAIL", what, got, want))
}

runs <- list(base = NULL, lat = c(lat_orgn = 10, lat_orgp = 1), tile = c(tile_orgn = 2, tile_orgp = 0.1),
             nsolr = c(wet_nsolr = 0.5), solnstl = c(wet_nsolr = 0.5, wet_solnstl = 1), nsetlr = c(wet_nsetlr = 0.2))
cl <- parallel::makePSOCKcluster(4)   # the runs are independent
parallel::clusterExport(cl, c("exe", "out", "files", "new_par", "run"))
runs$routed <- runs$tile
dirs <- parallel::clusterMap(cl, run, names(runs), runs, names(runs) == "routed", .scheduling = "dynamic")
parallel::stopCluster(cl)
area <- { x <- readLines(file.path(base, "hru.con")); as.numeric(sapply(strsplit(trimws(x[-(1:2)]), " +"), `[`, 4)) }
ls <- lapply(dirs, read_out, "hru_ls_yr.txt"); wb <- lapply(dirs, read_out, "hru_wb_yr.txt")
wet <- lapply(dirs, read_out, "wetland_yr.txt"); hyd <- lapply(dirs, read_out, "hydout_yr.txt")
kg <- function(d, col) sum(d[[col]] * area[d$unit])
# Routing units below about 8.5 ha have a delivery ratio < 1 for organic N, organic P and dissolved P
# (dr_ru), so loads of the unit and of the HRU are compared only for larger units (one HRU per unit).
big <- which(area > 8.5)
til <- function(d, col) sum(d[d$type == "ru" & d$hyd_typ == "til" & as.integer(sub("\\D+", "", d$name)) %in% big, col])
kg_big <- function(d, col) kg(d[d$unit %in% big, ], col)

cat("Fix 28: organic N and P in lateral flow (mm x mg/l / 100 = kg/ha)\n")
check("organic N added by lat_orgn = 10 mg/l, kg", kg(ls$lat, "sedorgn") - kg(ls$base, "sedorgn"), kg(wb$lat, "latq") * 10 / 100, 0.05)
check("organic P added by lat_orgp = 1 mg/l, kg", kg(ls$lat, "sedorgp") - kg(ls$base, "sedorgp"), kg(wb$lat, "latq") * 1 / 100, 0.05)
cat("Fix 29: dissolved P from drains leaves with the drain water\n")
check("dissolved P in the drain hydrographs, kg", til(hyd$base, "solp"), kg_big(ls$base, "tilelabp"))
cat("Option 30: organic N and P in drain water\n")
check("off by default: organic N in drain water, kg", til(hyd$base, "orgn"), 0)
check("tile_orgn = 2 mg/l: organic N in drain water, kg", til(hyd$tile, "orgn"), kg_big(wb$tile, "qtile") * 2 / 100)
check("tile_orgp = 0.1 mg/l: organic P in drain water, kg", til(hyd$tile, "sedp"), kg_big(wb$tile, "qtile") * 0.1 / 100)
rt <- hyd$routed; to_ru <- rt[rt$type == "ru" & rt$hyd_typ == "til" & rt$objtyp == "ru", ]
res["routed"] <- nrow(to_ru) > 0 && sum(to_ru$orgn) > 0
cat(sprintf("%-4s drains routed to another unit: %d rows, %.4g kg organic N\n", if (res["routed"]) "ok" else "FAIL", nrow(to_ru), sum(to_ru$orgn)))
m <- readLines(file.path(dirs$routed, "diagnostics.out")); cat(tail(m, 12), sep = "\n")
cat("Option 31: wetland nitrogen settling\n")
less <- function(what, got, than) { ok <- isTRUE(got < 0.95 * than); res[what] <<- ok
  cat(sprintf("%-4s %-62s got %.5g, must be below %.5g\n", if (ok) "ok" else "FAIL", what, got, 0.95 * than)) }
less("wet_nsolr = 0.5 lowers NO3 leaving wetlands, kg", sum(wet$nsolr$no3_out), sum(wet$base$no3_out))
less("wet_solnstl = 1 lowers it further, kg", sum(wet$solnstl$no3_out), sum(wet$nsolr$no3_out))
less("wet_nsetlr = 0.2 lowers organic N leaving wetlands, kg", sum(wet$nsetlr$orgn_out), sum(wet$base$orgn_out))
cat("Water is not changed by any of these\n")
for (n in setdiff(names(dirs), c("base", "routed"))) check(paste("water yield,", n), kg(wb[[n]], "wateryld"), kg(wb$base, "wateryld"), 1e-6)
if (length(a) > 3) {   # total loads against the exe before the change
  # surqsolp is left out: drain P no longer goes into the soil of the next unit, so it falls a little
  old <- read_out(a[4], "hru_ls_yr.txt")
  for (v in c("sedorgn", "surqno3", "lat3no3", "tileno3", "tilelabp")) check(paste("unchanged from the old exe:", v), kg(ls$base, v), kg(old, v), 1e-4)
}
cat(sum(res), "of", length(res), "checks passed\n"); if (!all(res)) quit(status = 1)
